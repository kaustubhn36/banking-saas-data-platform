-- =============================================================================
-- Module 4 · 05  Row-level security (RLS) and permissions
--
-- The application connects as a role in app_tenant_user and, at the start of
-- every transaction, says which bank it's working for:
--     SET LOCAL app.tenant_id = 'T001';
-- From then on PostgreSQL itself adds "AND tenant_id = 'T001'" to every query
-- on these tables. Forgetting a WHERE clause can no longer leak another bank's data.
--
-- If app.tenant_id is NOT set, the policy compares with NULL and returns
-- NO rows: the safe default ("fail closed").
--
-- etl_reader (the data platform) has a separate policy that sees all tenants,
-- because extraction for the lake (Module 7) runs across every bank.
--
-- Note: the table OWNER (the admin who created them) bypasses RLS. That's why
-- tests switch role with SET ROLE. Safe to re-run.
-- =============================================================================

-- The tenant the current session is acting for, or NULL if none was set.
CREATE OR REPLACE FUNCTION platform.current_tenant_id()
RETURNS text
LANGUAGE sql STABLE AS $$
  SELECT nullif(current_setting('app.tenant_id', true), '')
$$;

-- Permissions: read-only for both roles.
GRANT USAGE ON SCHEMA platform, ref, core, util TO app_tenant_user, etl_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA ref  TO app_tenant_user, etl_reader;
GRANT SELECT ON ALL TABLES IN SCHEMA core TO app_tenant_user, etl_reader;
GRANT SELECT ON platform.tenant           TO app_tenant_user, etl_reader;
GRANT EXECUTE ON FUNCTION platform.current_tenant_id() TO app_tenant_user, etl_reader;

-- Turn on RLS and (re)create the two policies on every tenant-owned table.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['platform.tenant','core.branch','core.customer','core.account','core.loan'] LOOP
    EXECUTE format('ALTER TABLE %s ENABLE ROW LEVEL SECURITY', t);

    EXECUTE format('DROP POLICY IF EXISTS tenant_isolation ON %s', t);
    EXECUTE format('CREATE POLICY tenant_isolation ON %s
                      FOR ALL TO app_tenant_user
                      USING (tenant_id = platform.current_tenant_id())
                      WITH CHECK (tenant_id = platform.current_tenant_id())', t);

    EXECUTE format('DROP POLICY IF EXISTS etl_read_all ON %s', t);
    EXECUTE format('CREATE POLICY etl_read_all ON %s
                      FOR SELECT TO etl_reader
                      USING (true)', t);
  END LOOP;
END $$;
