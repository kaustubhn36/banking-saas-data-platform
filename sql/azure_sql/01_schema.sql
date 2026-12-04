-- =============================================================================
-- Module 5 · 01  Card platform schema (Azure SQL Database, T-SQL)
--
-- Schemas:  ref (lookup tables) · cards (the card platform's data) · staging (raw load + log)
-- Safe to re-run: every object is created only if it doesn't exist, and the
-- lookup rows are inserted only if they're missing.
-- Allowed codes live in lookup tables (ref.*), never as literals in code.
-- =============================================================================
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
IF SCHEMA_ID('ref')     IS NULL EXEC ('CREATE SCHEMA ref');
IF SCHEMA_ID('cards')   IS NULL EXEC ('CREATE SCHEMA cards');
IF SCHEMA_ID('staging') IS NULL EXEC ('CREATE SCHEMA staging');
GO

-- ---------------------------------------------------------------- lookup tables
IF OBJECT_ID('ref.tenant') IS NULL
CREATE TABLE ref.tenant (
    tenant_id    char(4)       NOT NULL CONSTRAINT pk_tenant PRIMARY KEY,
    tenant_name  nvarchar(100) NOT NULL,
    CONSTRAINT ck_tenant_id_format CHECK (tenant_id LIKE 'T[0-9][0-9][0-9]')
);
IF OBJECT_ID('ref.merchant_category') IS NULL
CREATE TABLE ref.merchant_category (
    merchant_category_code varchar(20)  NOT NULL CONSTRAINT pk_merchant_category PRIMARY KEY,
    description            nvarchar(100) NOT NULL
);
IF OBJECT_ID('ref.card_txn_status') IS NULL
CREATE TABLE ref.card_txn_status (
    status_code  varchar(20)   NOT NULL CONSTRAINT pk_card_txn_status PRIMARY KEY,
    description  nvarchar(100) NOT NULL
);
IF OBJECT_ID('ref.currency') IS NULL
CREATE TABLE ref.currency (
    currency_code char(3)       NOT NULL CONSTRAINT pk_currency PRIMARY KEY,
    description   nvarchar(100) NOT NULL
);
IF OBJECT_ID('ref.yes_no_flag') IS NULL
CREATE TABLE ref.yes_no_flag (          -- maps the source's Y/N text to a bit
    flag_code   char(1) NOT NULL CONSTRAINT pk_yes_no_flag PRIMARY KEY,
    flag_value  bit     NOT NULL
);
GO

INSERT INTO ref.merchant_category (merchant_category_code, description)
SELECT v.code, v.description FROM (VALUES
    ('FOOD', N'Restaurants and food delivery'), ('SHOPPING', N'Retail and e-commerce'),
    ('TRAVEL', N'Airlines, rail, hotels, cabs'), ('ENTERTAINMENT', N'Movies, events, streaming'),
    ('FUEL', N'Fuel stations'), ('HEALTH', N'Pharmacies, hospitals, clinics'),
    ('GROCERY', N'Supermarkets and grocery')) AS v(code, description)
WHERE NOT EXISTS (SELECT 1 FROM ref.merchant_category m WHERE m.merchant_category_code = v.code);

INSERT INTO ref.card_txn_status (status_code, description)
SELECT v.code, v.description FROM (VALUES
    ('APPROVED', N'Authorised by the issuer'), ('DECLINED', N'Refused by the issuer'),
    ('REVERSED', N'Approved, then cancelled (refund or dispute)')) AS v(code, description)
WHERE NOT EXISTS (SELECT 1 FROM ref.card_txn_status s WHERE s.status_code = v.code);

INSERT INTO ref.currency (currency_code, description)
SELECT v.code, v.description FROM (VALUES ('INR', N'Indian rupee')) AS v(code, description)
WHERE NOT EXISTS (SELECT 1 FROM ref.currency c WHERE c.currency_code = v.code);

INSERT INTO ref.yes_no_flag (flag_code, flag_value)
SELECT v.code, v.value FROM (VALUES ('Y', 1), ('N', 0)) AS v(code, value)
WHERE NOT EXISTS (SELECT 1 FROM ref.yes_no_flag f WHERE f.flag_code = v.code);
GO

-- ---------------------------------------------------------------- the card table
IF OBJECT_ID('cards.card_transaction') IS NULL
CREATE TABLE cards.card_transaction (
    tenant_id               char(4)        NOT NULL,
    card_txn_id             varchar(12)    NOT NULL,
    card_id                 varchar(12)    NOT NULL,
    customer_id             varchar(10)    NOT NULL,
    txn_ts                  datetime2(0)   NOT NULL,     -- source time, UTC
    merchant_name           nvarchar(100)  NOT NULL,
    merchant_category_code  varchar(20)    NOT NULL,
    amount                  decimal(18,2)  NOT NULL,
    currency_code           char(3)        NOT NULL,
    city                    nvarchar(60)   NOT NULL,
    status_code             varchar(20)    NOT NULL,
    is_international        bit            NOT NULL,
    created_at              datetime2(3)   NOT NULL CONSTRAINT df_card_txn_created DEFAULT sysutcdatetime(),
    updated_at              datetime2(3)   NOT NULL CONSTRAINT df_card_txn_updated DEFAULT sysutcdatetime(),
    -- tenant first, like every table in this project (Module 4, section 4.3)
    CONSTRAINT pk_card_transaction PRIMARY KEY (tenant_id, card_txn_id),
    CONSTRAINT fk_card_txn_tenant   FOREIGN KEY (tenant_id)              REFERENCES ref.tenant (tenant_id),
    CONSTRAINT fk_card_txn_category FOREIGN KEY (merchant_category_code) REFERENCES ref.merchant_category (merchant_category_code),
    CONSTRAINT fk_card_txn_currency FOREIGN KEY (currency_code)          REFERENCES ref.currency (currency_code),
    CONSTRAINT fk_card_txn_status   FOREIGN KEY (status_code)            REFERENCES ref.card_txn_status (status_code),
    CONSTRAINT ck_card_txn_amount_positive CHECK (amount > 0)
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_card_txn_customer' AND object_id = OBJECT_ID('cards.card_transaction'))
    CREATE INDEX ix_card_txn_customer ON cards.card_transaction (tenant_id, customer_id);
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = 'ix_card_txn_updated_at' AND object_id = OBJECT_ID('cards.card_transaction'))
    CREATE INDEX ix_card_txn_updated_at ON cards.card_transaction (updated_at);
GO

-- No updated_at trigger here (unlike Module 4): with CDC, a trigger's extra UPDATE
-- would be captured as a second change for every real change. Writers set
-- updated_at = sysutcdatetime() themselves, and CDC doesn't depend on it anyway.

-- ---------------------------------------------------------------- staging and load log
IF OBJECT_ID('staging.tenants_raw') IS NULL
CREATE TABLE staging.tenants_raw (
    tenant_id nvarchar(200) NULL, tenant_name nvarchar(200) NULL, home_city nvarchar(200) NULL,
    [plan] nvarchar(200) NULL, onboarded_date nvarchar(200) NULL, status nvarchar(200) NULL
);
IF OBJECT_ID('staging.card_transactions_raw') IS NULL
CREATE TABLE staging.card_transactions_raw (   -- every column is text: the raw file, as received
    tenant_id nvarchar(200) NULL, card_txn_id nvarchar(200) NULL, card_id nvarchar(200) NULL,
    customer_id nvarchar(200) NULL, txn_ts nvarchar(200) NULL, merchant_name nvarchar(200) NULL,
    merchant_category nvarchar(200) NULL, amount nvarchar(200) NULL, currency nvarchar(200) NULL,
    city nvarchar(200) NULL, status nvarchar(200) NULL, is_international nvarchar(200) NULL
);
IF OBJECT_ID('staging.load_batch') IS NULL
CREATE TABLE staging.load_batch (
    batch_id       int IDENTITY(1,1) NOT NULL CONSTRAINT pk_load_batch PRIMARY KEY,
    started_at     datetime2(3) NOT NULL CONSTRAINT df_load_batch_started DEFAULT sysutcdatetime(),
    rows_read      int NULL, rows_inserted int NULL, rows_updated int NULL,
    rows_unchanged int NULL, rows_rejected int NULL
);
IF OBJECT_ID('staging.load_reject') IS NULL
CREATE TABLE staging.load_reject (
    reject_id     int IDENTITY(1,1) NOT NULL CONSTRAINT pk_load_reject PRIMARY KEY,
    batch_id      int NOT NULL CONSTRAINT fk_load_reject_batch REFERENCES staging.load_batch (batch_id),
    tenant_id     nvarchar(200) NULL,
    business_key  nvarchar(200) NULL,
    reason        nvarchar(400) NOT NULL
);
GO
