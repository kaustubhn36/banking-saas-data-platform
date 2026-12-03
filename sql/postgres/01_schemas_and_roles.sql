-- =============================================================================
-- Module 4 · 01  Schemas, roles and helper functions
-- Database: corebanking (PostgreSQL 16+). Run as the server admin. Safe to re-run.
-- =============================================================================
--   platform : SaaS-level data (the tenant register)
--   ref      : reference (lookup) data: every allowed code lives in a table
--   core     : core-banking tables, one row per (tenant_id, business key)
--   staging  : raw CSV text exactly as received, plus load rejects
--   util     : small helper functions
-- =============================================================================

CREATE SCHEMA IF NOT EXISTS platform;
CREATE SCHEMA IF NOT EXISTS ref;
CREATE SCHEMA IF NOT EXISTS core;
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS util;

-- Nobody but the owner creates objects in public.
REVOKE CREATE ON SCHEMA public FROM PUBLIC;

-- -----------------------------------------------------------------------------
-- Roles (group roles, NOLOGIN). Logins are granted these roles.
--   app_tenant_user : what the banking application uses. Sees ONE tenant,
--                     enforced by row-level security (05_row_level_security.sql)
--   etl_reader      : what the data platform uses to extract (Module 7). Reads
--                     every tenant, read-only.
-- -----------------------------------------------------------------------------
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_tenant_user') THEN
    CREATE ROLE app_tenant_user NOLOGIN;
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'etl_reader') THEN
    CREATE ROLE etl_reader NOLOGIN;
  END IF;
END $$;

-- Let the admin switch into these roles to test them (SET ROLE ...).
-- On PostgreSQL 16+ the creator of a role has ADMIN on it but not SET, so grant it.
GRANT app_tenant_user TO CURRENT_USER;
GRANT etl_reader      TO CURRENT_USER;

-- -----------------------------------------------------------------------------
-- util.parse_iso_date: strict yyyy-MM-dd. Returns the date, or raises an error
-- with a clear message. Strict on purpose: '15/08/1985' is ambiguous (15 Aug or
-- a typo?) and must not be guessed silently.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION util.parse_iso_date(p_value text, p_column text)
RETURNS date
LANGUAGE plpgsql IMMUTABLE AS $$
BEGIN
  IF p_value IS NULL OR btrim(p_value) = '' THEN
    RETURN NULL;
  END IF;
  IF btrim(p_value) !~ '^\d{4}-\d{2}-\d{2}$' THEN
    RAISE EXCEPTION '% "%" is not in yyyy-MM-dd format', p_column, p_value
      USING ERRCODE = 'invalid_datetime_format';
  END IF;
  RETURN btrim(p_value)::date;   -- raises for impossible dates such as 1990-02-30
END $$;

-- util.clean_code: how codes are normalised before they're matched against
-- the ref tables ('  verified ' -> 'VERIFIED'). Empty means "no value".
CREATE OR REPLACE FUNCTION util.clean_code(p_value text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
  SELECT nullif(upper(btrim(p_value)), '')
$$;

-- util.clean_text: trims, empty -> NULL. Does NOT change case or content:
-- free text is stored as the bank sent it (Silver standardises it, Module 10).
CREATE OR REPLACE FUNCTION util.clean_text(p_value text)
RETURNS text
LANGUAGE sql IMMUTABLE AS $$
  SELECT nullif(btrim(p_value), '')
$$;

-- util.touch_updated_at: keeps updated_at honest. If an UPDATE doesn't set
-- updated_at itself, stamp the current time. Incremental loads (Module 8)
-- depend on this column, so it must change on every update.
CREATE OR REPLACE FUNCTION util.touch_updated_at()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.updated_at IS NOT DISTINCT FROM OLD.updated_at THEN
    NEW.updated_at := now();
  END IF;
  RETURN NEW;
END $$;
