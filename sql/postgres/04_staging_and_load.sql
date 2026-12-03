-- =============================================================================
-- Module 4 · 04  Staging tables and the load procedure
--
-- How data gets in:
--   1. \copy each CSV into staging.*_raw  (every column is text: nothing is lost)
--   2. CALL staging.load_all();           (raw -> core, row by row)
--      * codes are normalised with util.clean_code ('savings ' -> 'SAVINGS')
--      * every row is inserted through the real constraints of core.*
--      * a row that breaks a constraint goes to staging.load_reject with the
--        constraint name and the database's own error message
--      * the same key twice: the newer updated_at wins, the older is skipped
--   3. SELECT * FROM staging.load_summary; shows what happened per table
--
-- The rules live in ONE place: the constraints of core.*. The load code has no
-- list of valid values or thresholds of its own.
-- Safe to re-run (it upserts; re-running loads nothing new).
-- =============================================================================

-- Source timestamps have no time zone ("2025-12-31 23:00:00"). The banks send
-- them in UTC, so say so explicitly instead of depending on the server setting.
CREATE OR REPLACE FUNCTION util.parse_source_timestamp(p_value text)
RETURNS timestamptz
LANGUAGE sql IMMUTABLE AS $$
  SELECT (nullif(btrim(p_value), '')::timestamp) AT TIME ZONE 'UTC'
$$;

-- Raw tables: column names match the CSV headers exactly.
CREATE TABLE IF NOT EXISTS staging.tenants_raw (
  tenant_id text, tenant_name text, home_city text, plan text, onboarded_date text, status text);

CREATE TABLE IF NOT EXISTS staging.branches_raw (
  tenant_id text, branch_id text, branch_name text, city text, state text, ifsc_code text,
  opened_date text, manager_name text, updated_at text);

CREATE TABLE IF NOT EXISTS staging.customers_raw (
  tenant_id text, customer_id text, first_name text, last_name text, date_of_birth text, gender text,
  email text, phone text, city text, state text, segment text, kyc_status text, home_branch_id text,
  created_at text, updated_at text);

CREATE TABLE IF NOT EXISTS staging.accounts_raw (
  tenant_id text, account_id text, customer_id text, branch_id text, account_type text, currency text,
  open_date text, status text, current_balance text, interest_rate text, updated_at text);

CREATE TABLE IF NOT EXISTS staging.loans_raw (
  tenant_id text, loan_id text, customer_id text, branch_id text, loan_type text, principal_amount text,
  interest_rate text, tenure_months text, start_date text, emi_amount text, outstanding_amount text,
  loan_status text, days_past_due text, updated_at text);

-- One row per load run.
CREATE TABLE IF NOT EXISTS staging.load_batch (
  batch_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  started_at  timestamptz NOT NULL DEFAULT now(),
  finished_at timestamptz
);

-- Per run, per table: how many rows were read, loaded, updated, skipped, rejected.
CREATE TABLE IF NOT EXISTS staging.load_result (
  batch_id      bigint NOT NULL REFERENCES staging.load_batch,
  table_name    text   NOT NULL,
  rows_read     int    NOT NULL,
  rows_inserted int    NOT NULL,
  rows_updated  int    NOT NULL,
  rows_skipped  int    NOT NULL,   -- duplicate or older version of a key already loaded
  rows_rejected int    NOT NULL,
  PRIMARY KEY (batch_id, table_name)
);

-- Every rejected row, with the reason the DATABASE gave.
CREATE TABLE IF NOT EXISTS staging.load_reject (
  reject_id       bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  batch_id        bigint NOT NULL REFERENCES staging.load_batch,
  table_name      text   NOT NULL,
  tenant_id       text,
  business_key    text,
  sql_state       text,
  constraint_name text,
  reason          text   NOT NULL,
  raw_row         jsonb  NOT NULL,
  rejected_at     timestamptz NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- Generic helper: record one rejected row.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE staging.log_reject(
  p_batch_id bigint, p_table text, p_tenant text, p_key text,
  p_state text, p_constraint text, p_reason text, p_raw jsonb)
LANGUAGE sql AS $$
  INSERT INTO staging.load_reject (batch_id, table_name, tenant_id, business_key,
                                   sql_state, constraint_name, reason, raw_row)
  VALUES (p_batch_id, p_table, util.clean_text(p_tenant), util.clean_text(p_key),
          p_state, nullif(p_constraint, ''), p_reason, p_raw);
$$;

-- -----------------------------------------------------------------------------
-- staging.load_table: loads one raw table into its core table.
--   p_insert_sql : an INSERT ... ON CONFLICT ... RETURNING (xmax = 0) statement
--                  that takes the raw row as $1 (jsonb). See load_all below.
--   p_key_column : the business-key column, for the reject log.
-- Rows are processed oldest updated_at first, so a newer version of the same
-- key is applied last and wins.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION staging.load_table(
  p_batch_id bigint, p_raw_table text, p_core_table text, p_key_column text, p_insert_sql text)
RETURNS staging.load_result
LANGUAGE plpgsql AS $$
DECLARE
  r           jsonb;
  v_inserted  boolean;
  v_state     text;
  v_constraint text;
  v_message   text;
  res         staging.load_result;
BEGIN
  res := ROW(p_batch_id, p_core_table, 0, 0, 0, 0, 0);

  FOR r IN EXECUTE format(
      'SELECT to_jsonb(t) FROM %s t ORDER BY t.%s NULLS FIRST',
      p_raw_table,
      CASE WHEN p_raw_table = 'staging.tenants_raw' THEN 'onboarded_date' ELSE 'updated_at' END)
  LOOP
    res.rows_read := res.rows_read + 1;
    BEGIN
      EXECUTE p_insert_sql INTO v_inserted USING r;
      IF v_inserted IS NULL THEN                 -- ON CONFLICT ... WHERE was false
        res.rows_skipped := res.rows_skipped + 1;
      ELSIF v_inserted THEN
        res.rows_inserted := res.rows_inserted + 1;
      ELSE
        res.rows_updated := res.rows_updated + 1;
      END IF;
    EXCEPTION WHEN others THEN
      GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE,
                              v_constraint = CONSTRAINT_NAME,
                              v_message = MESSAGE_TEXT;
      CALL staging.log_reject(p_batch_id, p_core_table, r->>'tenant_id', r->>p_key_column,
                              v_state, v_constraint, v_message, r);
      res.rows_rejected := res.rows_rejected + 1;
    END;
  END LOOP;

  INSERT INTO staging.load_result VALUES (res.*);
  RETURN res;
END $$;

-- -----------------------------------------------------------------------------
-- staging.load_all: loads every table in dependency order.
-- Each INSERT maps raw text to real types. If the newer version of a key
-- arrives later, ON CONFLICT updates the row; an identical or older copy is skipped.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE staging.load_all()
LANGUAGE plpgsql AS $$
DECLARE
  v_batch bigint;
BEGIN
  INSERT INTO staging.load_batch DEFAULT VALUES RETURNING batch_id INTO v_batch;

  PERFORM staging.load_table(v_batch, 'staging.tenants_raw', 'platform.tenant', 'tenant_id', $sql$
    INSERT INTO platform.tenant (tenant_id, tenant_name, home_city, plan_code, onboarded_date, status_code)
    VALUES (util.clean_text($1->>'tenant_id'), util.clean_text($1->>'tenant_name'), util.clean_text($1->>'home_city'),
            util.clean_code($1->>'plan'), util.parse_iso_date($1->>'onboarded_date', 'onboarded_date'),
            util.clean_code($1->>'status'))
    ON CONFLICT (tenant_id) DO UPDATE
      SET tenant_name = EXCLUDED.tenant_name, home_city = EXCLUDED.home_city, plan_code = EXCLUDED.plan_code,
          onboarded_date = EXCLUDED.onboarded_date, status_code = EXCLUDED.status_code
      WHERE (platform.tenant.tenant_name, platform.tenant.home_city, platform.tenant.plan_code,
             platform.tenant.onboarded_date, platform.tenant.status_code)
            IS DISTINCT FROM
            (EXCLUDED.tenant_name, EXCLUDED.home_city, EXCLUDED.plan_code, EXCLUDED.onboarded_date, EXCLUDED.status_code)
    RETURNING (xmax = 0)
  $sql$);

  PERFORM staging.load_table(v_batch, 'staging.branches_raw', 'core.branch', 'branch_id', $sql$
    INSERT INTO core.branch (tenant_id, branch_id, branch_name, city, state, ifsc_code, opened_date, manager_name, updated_at)
    VALUES (util.clean_text($1->>'tenant_id'), util.clean_code($1->>'branch_id'), util.clean_text($1->>'branch_name'),
            util.clean_text($1->>'city'), util.clean_text($1->>'state'), util.clean_code($1->>'ifsc_code'),
            util.parse_iso_date($1->>'opened_date', 'opened_date'), util.clean_text($1->>'manager_name'),
            util.parse_source_timestamp($1->>'updated_at'))
    ON CONFLICT (tenant_id, branch_id) DO UPDATE
      SET branch_name = EXCLUDED.branch_name, city = EXCLUDED.city, state = EXCLUDED.state,
          ifsc_code = EXCLUDED.ifsc_code, opened_date = EXCLUDED.opened_date,
          manager_name = EXCLUDED.manager_name, updated_at = EXCLUDED.updated_at
      WHERE core.branch.updated_at < EXCLUDED.updated_at
    RETURNING (xmax = 0)
  $sql$);

  PERFORM staging.load_table(v_batch, 'staging.customers_raw', 'core.customer', 'customer_id', $sql$
    INSERT INTO core.customer (tenant_id, customer_id, first_name, last_name, date_of_birth, gender, email, phone,
                               city, state, segment_code, kyc_status_code, home_branch_id, created_at, updated_at)
    VALUES (util.clean_text($1->>'tenant_id'), util.clean_code($1->>'customer_id'),
            util.clean_text($1->>'first_name'), util.clean_text($1->>'last_name'),
            util.parse_iso_date($1->>'date_of_birth', 'date_of_birth'), util.clean_text($1->>'gender'),
            util.clean_text($1->>'email'), util.clean_text($1->>'phone'),
            util.clean_text($1->>'city'), util.clean_text($1->>'state'),
            util.clean_code($1->>'segment'), util.clean_code($1->>'kyc_status'), util.clean_code($1->>'home_branch_id'),
            util.parse_source_timestamp($1->>'created_at'), util.parse_source_timestamp($1->>'updated_at'))
    ON CONFLICT (tenant_id, customer_id) DO UPDATE
      SET first_name = EXCLUDED.first_name, last_name = EXCLUDED.last_name, date_of_birth = EXCLUDED.date_of_birth,
          gender = EXCLUDED.gender, email = EXCLUDED.email, phone = EXCLUDED.phone, city = EXCLUDED.city,
          state = EXCLUDED.state, segment_code = EXCLUDED.segment_code, kyc_status_code = EXCLUDED.kyc_status_code,
          home_branch_id = EXCLUDED.home_branch_id, updated_at = EXCLUDED.updated_at
      WHERE core.customer.updated_at < EXCLUDED.updated_at
    RETURNING (xmax = 0)
  $sql$);

  PERFORM staging.load_table(v_batch, 'staging.accounts_raw', 'core.account', 'account_id', $sql$
    INSERT INTO core.account (tenant_id, account_id, customer_id, branch_id, account_type_code, currency_code,
                              open_date, account_status_code, current_balance, interest_rate, updated_at)
    VALUES (util.clean_text($1->>'tenant_id'), util.clean_code($1->>'account_id'), util.clean_code($1->>'customer_id'),
            util.clean_code($1->>'branch_id'), util.clean_code($1->>'account_type'), util.clean_code($1->>'currency'),
            util.parse_iso_date($1->>'open_date', 'open_date'), util.clean_code($1->>'status'),
            util.clean_text($1->>'current_balance')::numeric, util.clean_text($1->>'interest_rate')::numeric,
            util.parse_source_timestamp($1->>'updated_at'))
    ON CONFLICT (tenant_id, account_id) DO UPDATE
      SET customer_id = EXCLUDED.customer_id, branch_id = EXCLUDED.branch_id,
          account_type_code = EXCLUDED.account_type_code, currency_code = EXCLUDED.currency_code,
          open_date = EXCLUDED.open_date, account_status_code = EXCLUDED.account_status_code,
          current_balance = EXCLUDED.current_balance, interest_rate = EXCLUDED.interest_rate,
          updated_at = EXCLUDED.updated_at
      WHERE core.account.updated_at < EXCLUDED.updated_at
    RETURNING (xmax = 0)
  $sql$);

  PERFORM staging.load_table(v_batch, 'staging.loans_raw', 'core.loan', 'loan_id', $sql$
    INSERT INTO core.loan (tenant_id, loan_id, customer_id, branch_id, loan_type_code, principal_amount, interest_rate,
                           tenure_months, start_date, emi_amount, outstanding_amount, loan_status_code, days_past_due, updated_at)
    VALUES (util.clean_text($1->>'tenant_id'), util.clean_code($1->>'loan_id'), util.clean_code($1->>'customer_id'),
            util.clean_code($1->>'branch_id'), util.clean_code($1->>'loan_type'),
            util.clean_text($1->>'principal_amount')::numeric, util.clean_text($1->>'interest_rate')::numeric,
            util.clean_text($1->>'tenure_months')::int, util.parse_iso_date($1->>'start_date', 'start_date'),
            util.clean_text($1->>'emi_amount')::numeric, util.clean_text($1->>'outstanding_amount')::numeric,
            util.clean_code($1->>'loan_status'), util.clean_text($1->>'days_past_due')::int,
            util.parse_source_timestamp($1->>'updated_at'))
    ON CONFLICT (tenant_id, loan_id) DO UPDATE
      SET customer_id = EXCLUDED.customer_id, branch_id = EXCLUDED.branch_id, loan_type_code = EXCLUDED.loan_type_code,
          principal_amount = EXCLUDED.principal_amount, interest_rate = EXCLUDED.interest_rate,
          tenure_months = EXCLUDED.tenure_months, start_date = EXCLUDED.start_date, emi_amount = EXCLUDED.emi_amount,
          outstanding_amount = EXCLUDED.outstanding_amount, loan_status_code = EXCLUDED.loan_status_code,
          days_past_due = EXCLUDED.days_past_due, updated_at = EXCLUDED.updated_at
      WHERE core.loan.updated_at < EXCLUDED.updated_at
    RETURNING (xmax = 0)
  $sql$);

  UPDATE staging.load_batch SET finished_at = now() WHERE batch_id = v_batch;
END $$;

-- Latest run at a glance.
CREATE OR REPLACE VIEW staging.load_summary AS
SELECT r.table_name, r.rows_read, r.rows_inserted, r.rows_updated, r.rows_skipped, r.rows_rejected
FROM staging.load_result r
WHERE r.batch_id = (SELECT max(batch_id) FROM staging.load_batch)
ORDER BY CASE r.table_name WHEN 'platform.tenant' THEN 1 WHEN 'core.branch' THEN 2
                           WHEN 'core.customer' THEN 3 WHEN 'core.account' THEN 4 ELSE 5 END;
