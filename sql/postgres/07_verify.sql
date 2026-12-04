-- =============================================================================
-- Module 4 · Verify the core-banking database. Read-only, any PostgreSQL 14+.
--
--   psql -d corebanking -f sql/postgres/07_verify.sql
--
-- Prints one PASS/FAIL row per check, then the totals. Goal: 0 failed.
-- The RLS checks switch to app_tenant_user inside a transaction that is
-- rolled back, so nothing changes.
-- =============================================================================
\set QUIET on
\pset footer off
BEGIN;
CREATE TEMP TABLE verify_result (n int, check_name text, found text, expected text) ON COMMIT DROP;
GRANT INSERT ON verify_result TO app_tenant_user;   -- the RLS checks below insert as that role

INSERT INTO verify_result VALUES
 (1,  'schemas platform, ref, core, staging, util',
      (SELECT count(*) FROM pg_namespace WHERE nspname IN ('platform','ref','core','staging','util'))::text, '5'),
 (2,  'lookup tables in ref',
      (SELECT count(*) FROM pg_tables WHERE schemaname = 'ref')::text, '9'),
 (3,  'tenants',            (SELECT count(*) FROM platform.tenant)::text, '3'),
 (4,  'branches loaded',    (SELECT count(*) FROM core.branch)::text,     '18'),
 (5,  'customers loaded',   (SELECT count(*) FROM core.customer)::text,   '596'),
 (6,  'accounts loaded',    (SELECT count(*) FROM core.account)::text,    '890'),
 (7,  'loans loaded',       (SELECT count(*) FROM core.loan)::text,       '146'),
 (8,  'rows rejected in the latest load',
      (SELECT count(*) FROM staging.load_reject
       WHERE batch_id = (SELECT max(batch_id) FROM staging.load_batch))::text, '19'),
 (9,  'newer version won (T002/C00065 phone)',
      (SELECT phone FROM core.customer WHERE tenant_id = 'T002' AND customer_id = 'C00065'), '+91-9000000001'),
 (10, 'row-level security enabled on tenant tables',
      (SELECT count(*) FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
       WHERE c.relrowsecurity AND (n.nspname, c.relname) IN
         (('platform','tenant'),('core','branch'),('core','customer'),('core','account'),('core','loan')))::text, '5'),
 (11, 'RLS policies (2 per table)',
      (SELECT count(*) FROM pg_policies WHERE schemaname IN ('platform','core'))::text, '10'),
 (12, 'updated_at indexes for incremental loads',
      (SELECT count(*) FROM pg_indexes WHERE schemaname = 'core' AND indexname LIKE '%updated_at')::text, '4'),
 (13, 'wrong join (customer_id only) returns too many rows',
      (SELECT count(*) FROM core.account a JOIN core.customer c ON c.customer_id = a.customer_id)::text, '2657'),
 (14, 'right join (tenant_id + customer_id)',
      (SELECT count(*) FROM core.account a JOIN core.customer c
         ON c.tenant_id = a.tenant_id AND c.customer_id = a.customer_id)::text, '890');

-- The RLS checks run as the application role.
SET LOCAL ROLE app_tenant_user;
INSERT INTO verify_result VALUES
 (15, 'RLS: app role sees 0 rows when no tenant is set',
      (SELECT count(*) FROM core.customer)::text, '0');
SET LOCAL app.tenant_id = 'T002';
INSERT INTO verify_result VALUES
 (16, 'RLS: app role as T002 sees only T002',
      (SELECT string_agg(DISTINCT tenant_id, ',') FROM core.customer), 'T002'),
 (17, 'RLS: T002 asking for T001 gets nothing',
      (SELECT count(*) FROM core.customer WHERE tenant_id = 'T001')::text, '0');
RESET ROLE;

SELECT CASE WHEN found IS NOT DISTINCT FROM expected THEN 'PASS' ELSE 'FAIL' END AS status,
       check_name,
       CASE WHEN found IS NOT DISTINCT FROM expected THEN found
            ELSE coalesce(found, 'nothing') || '  (expected ' || expected || ')' END AS result
FROM verify_result ORDER BY n;

SELECT count(*) FILTER (WHERE found IS NOT DISTINCT FROM expected)     AS passed,
       count(*) FILTER (WHERE found IS DISTINCT FROM expected)         AS failed
FROM verify_result;
ROLLBACK;
