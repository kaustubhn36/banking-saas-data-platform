-- =============================================================================
-- Module 4 · 02  Reference (lookup) tables and the tenant register
-- Every allowed code lives in a table, never hard-coded in a CHECK or a function.
-- Adding a new code (e.g. a new loan type) is an INSERT, not a schema change.
-- Safe to re-run.
-- =============================================================================

CREATE TABLE IF NOT EXISTS ref.saas_plan (
  plan_code     text PRIMARY KEY,
  description   text NOT NULL
);

CREATE TABLE IF NOT EXISTS ref.tenant_status (
  status_code   text PRIMARY KEY,
  description   text NOT NULL
);

-- Only currencies the platform accepts for accounts are listed. To accept a new
-- currency, insert it here: no code change.
CREATE TABLE IF NOT EXISTS ref.currency (
  currency_code text PRIMARY KEY,
  description   text NOT NULL
);

CREATE TABLE IF NOT EXISTS ref.customer_segment (
  segment_code  text PRIMARY KEY,
  description   text NOT NULL
);

CREATE TABLE IF NOT EXISTS ref.kyc_status (
  kyc_status_code text PRIMARY KEY,
  description     text NOT NULL
);

CREATE TABLE IF NOT EXISTS ref.account_type (
  account_type_code text PRIMARY KEY,
  description       text NOT NULL
);

CREATE TABLE IF NOT EXISTS ref.account_status (
  account_status_code text PRIMARY KEY,
  description         text NOT NULL
);

CREATE TABLE IF NOT EXISTS ref.loan_type (
  loan_type_code text PRIMARY KEY,
  description    text NOT NULL
);

CREATE TABLE IF NOT EXISTS ref.loan_status (
  loan_status_code text PRIMARY KEY,
  description      text NOT NULL
);

-- Reference data. ON CONFLICT keeps re-runs harmless and lets you edit descriptions.
INSERT INTO ref.saas_plan VALUES
  ('ENTERPRISE', 'Enterprise plan: dedicated support, higher limits'),
  ('STANDARD',   'Standard plan')
ON CONFLICT (plan_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.tenant_status VALUES
  ('ACTIVE',    'Live on the platform'),
  ('SUSPENDED', 'Temporarily blocked'),
  ('OFFBOARDED','Left the platform; data retained per contract')
ON CONFLICT (status_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.currency VALUES
  ('INR', 'Indian rupee')
ON CONFLICT (currency_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.customer_segment VALUES
  ('RETAIL',    'Individual customers'),
  ('PREMIUM',   'High-value individual customers'),
  ('CORPORATE', 'Companies')
ON CONFLICT (segment_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.kyc_status VALUES
  ('VERIFIED', 'Know-your-customer checks passed'),
  ('PENDING',  'KYC documents under review'),
  ('REJECTED', 'KYC failed')
ON CONFLICT (kyc_status_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.account_type VALUES
  ('SAVINGS',       'Savings account'),
  ('CURRENT',       'Current account'),
  ('SALARY',        'Salary account'),
  ('FIXED_DEPOSIT', 'Fixed deposit')
ON CONFLICT (account_type_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.account_status VALUES
  ('ACTIVE',  'Open and in use'),
  ('DORMANT', 'No activity for a long period'),
  ('CLOSED',  'Closed')
ON CONFLICT (account_status_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.loan_type VALUES
  ('HOME', 'Home loan'), ('PERSONAL', 'Personal loan'), ('AUTO', 'Vehicle loan'),
  ('EDUCATION', 'Education loan'), ('BUSINESS', 'Business loan')
ON CONFLICT (loan_type_code) DO UPDATE SET description = EXCLUDED.description;

INSERT INTO ref.loan_status VALUES
  ('ACTIVE', 'Repaying'), ('CLOSED', 'Fully repaid'),
  ('DEFAULTED', 'Missed payments'), ('NPA', 'Non-performing asset (90+ days past due)')
ON CONFLICT (loan_status_code) DO UPDATE SET description = EXCLUDED.description;

-- -----------------------------------------------------------------------------
-- The tenant register: every customer bank on the platform.
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS platform.tenant (
  tenant_id      text PRIMARY KEY,
  tenant_name    text NOT NULL,
  home_city      text,
  plan_code      text NOT NULL REFERENCES ref.saas_plan,
  onboarded_date date NOT NULL,
  status_code    text NOT NULL REFERENCES ref.tenant_status,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT ck_tenant_id_format CHECK (tenant_id ~ '^T[0-9]{3}$')
);
