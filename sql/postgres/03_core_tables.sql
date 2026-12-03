-- =============================================================================
-- Module 4 · 03  Core-banking tables (multi-tenant)
--
-- The three rules of this schema:
--   1. tenant_id is the FIRST column of every primary key.
--      Business IDs restart per bank: C00001 exists three times.
--   2. Every foreign key includes tenant_id, so a Northwind account can never
--      point at a Contoso customer, even by mistake.
--   3. Codes reference ref.* tables; numbers and dates are real types with
--      named CHECK constraints. Bad data fails loudly at the source.
-- Safe to re-run.
-- =============================================================================

CREATE TABLE IF NOT EXISTS core.branch (
  tenant_id     text NOT NULL REFERENCES platform.tenant,
  branch_id     text NOT NULL,
  branch_name   text NOT NULL,
  city          text,
  state         text,
  ifsc_code     text NOT NULL,
  opened_date   date NOT NULL,
  manager_name  text,
  created_at    timestamptz NOT NULL DEFAULT now(),
  updated_at    timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pk_branch PRIMARY KEY (tenant_id, branch_id),
  CONSTRAINT uq_branch_ifsc UNIQUE (ifsc_code)
);

CREATE TABLE IF NOT EXISTS core.customer (
  tenant_id       text NOT NULL REFERENCES platform.tenant,
  customer_id     text NOT NULL,
  first_name      text NOT NULL,
  last_name       text NOT NULL,
  date_of_birth   date,
  gender          text,                         -- free text in the source; standardised in Silver
  email           text,
  phone           text,
  city            text,
  state           text,
  segment_code    text NOT NULL REFERENCES ref.customer_segment,
  kyc_status_code text NOT NULL REFERENCES ref.kyc_status,
  home_branch_id  text NOT NULL,
  created_at      timestamptz NOT NULL DEFAULT now(),
  updated_at      timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pk_customer PRIMARY KEY (tenant_id, customer_id),
  CONSTRAINT fk_customer_home_branch FOREIGN KEY (tenant_id, home_branch_id)
    REFERENCES core.branch (tenant_id, branch_id),
  CONSTRAINT ck_customer_born_before_joining CHECK (date_of_birth < created_at::date)
);

CREATE TABLE IF NOT EXISTS core.account (
  tenant_id           text NOT NULL REFERENCES platform.tenant,
  account_id          text NOT NULL,
  customer_id         text NOT NULL,
  branch_id           text NOT NULL,
  account_type_code   text NOT NULL REFERENCES ref.account_type,
  currency_code       text NOT NULL REFERENCES ref.currency,
  open_date           date NOT NULL,
  account_status_code text NOT NULL REFERENCES ref.account_status,
  current_balance     numeric(18,2) NOT NULL,
  interest_rate       numeric(5,2)  NOT NULL,
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pk_account PRIMARY KEY (tenant_id, account_id),
  CONSTRAINT fk_account_customer FOREIGN KEY (tenant_id, customer_id)
    REFERENCES core.customer (tenant_id, customer_id),
  CONSTRAINT fk_account_branch FOREIGN KEY (tenant_id, branch_id)
    REFERENCES core.branch (tenant_id, branch_id),
  CONSTRAINT ck_account_balance_not_negative CHECK (current_balance >= 0),
  CONSTRAINT ck_account_rate_not_negative    CHECK (interest_rate >= 0)
);

CREATE TABLE IF NOT EXISTS core.loan (
  tenant_id          text NOT NULL REFERENCES platform.tenant,
  loan_id            text NOT NULL,
  customer_id        text NOT NULL,
  branch_id          text NOT NULL,
  loan_type_code     text NOT NULL REFERENCES ref.loan_type,
  principal_amount   numeric(18,2) NOT NULL,
  interest_rate      numeric(5,2)  NOT NULL,
  tenure_months      integer NOT NULL,
  start_date         date NOT NULL,
  emi_amount         numeric(18,2) NOT NULL,
  outstanding_amount numeric(18,2) NOT NULL,
  loan_status_code   text NOT NULL REFERENCES ref.loan_status,
  days_past_due      integer NOT NULL DEFAULT 0,
  created_at         timestamptz NOT NULL DEFAULT now(),
  updated_at         timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT pk_loan PRIMARY KEY (tenant_id, loan_id),
  CONSTRAINT fk_loan_customer FOREIGN KEY (tenant_id, customer_id)
    REFERENCES core.customer (tenant_id, customer_id),
  CONSTRAINT fk_loan_branch FOREIGN KEY (tenant_id, branch_id)
    REFERENCES core.branch (tenant_id, branch_id),
  CONSTRAINT ck_loan_amount_principal_positive CHECK (principal_amount > 0),
  CONSTRAINT ck_loan_outstanding_in_range      CHECK (outstanding_amount BETWEEN 0 AND principal_amount),
  CONSTRAINT ck_loan_tenure_positive           CHECK (tenure_months > 0),
  CONSTRAINT ck_loan_days_past_due_not_negative CHECK (days_past_due >= 0)
);

-- -----------------------------------------------------------------------------
-- updated_at maintenance: every UPDATE moves updated_at forward unless the
-- statement sets it explicitly (the initial load copies the bank's own value).
-- -----------------------------------------------------------------------------
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['platform.tenant','core.branch','core.customer','core.account','core.loan'] LOOP
    EXECUTE format('DROP TRIGGER IF EXISTS trg_touch_updated_at ON %s', t);
    EXECUTE format('CREATE TRIGGER trg_touch_updated_at BEFORE UPDATE ON %s
                    FOR EACH ROW EXECUTE FUNCTION util.touch_updated_at()', t);
  END LOOP;
END $$;

-- -----------------------------------------------------------------------------
-- Indexes. Primary keys already index (tenant_id, id). Add:
--   * the "child" side of every foreign key (PostgreSQL doesn't do this for you)
--   * updated_at, for incremental extraction (Module 8: WHERE updated_at > watermark)
-- -----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS ix_customer_home_branch ON core.customer (tenant_id, home_branch_id);
CREATE INDEX IF NOT EXISTS ix_account_customer     ON core.account  (tenant_id, customer_id);
CREATE INDEX IF NOT EXISTS ix_account_branch       ON core.account  (tenant_id, branch_id);
CREATE INDEX IF NOT EXISTS ix_loan_customer        ON core.loan     (tenant_id, customer_id);
CREATE INDEX IF NOT EXISTS ix_loan_branch          ON core.loan     (tenant_id, branch_id);

CREATE INDEX IF NOT EXISTS ix_branch_updated_at    ON core.branch   (updated_at);
CREATE INDEX IF NOT EXISTS ix_customer_updated_at  ON core.customer (updated_at);
CREATE INDEX IF NOT EXISTS ix_account_updated_at   ON core.account  (updated_at);
CREATE INDEX IF NOT EXISTS ix_loan_updated_at      ON core.loan     (updated_at);
