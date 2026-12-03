-- =============================================================================
-- Module 4 · 06  Explore and test (run section by section; read-only except
-- the clearly marked UPDATE test, which is rolled back)
-- =============================================================================

-- 1. What did the load do? ----------------------------------------------------
SELECT * FROM staging.load_summary;

-- 2. Why was each row rejected? ------------------------------------------------
SELECT table_name, tenant_id, business_key, constraint_name, left(reason, 90) AS reason
FROM staging.load_reject
WHERE batch_id = (SELECT max(batch_id) FROM staging.load_batch)
ORDER BY table_name, tenant_id, business_key;

-- 3. Rows per tenant ---------------------------------------------------------------
SELECT t.tenant_id, t.tenant_name,
       (SELECT count(*) FROM core.branch   b WHERE b.tenant_id = t.tenant_id) AS branches,
       (SELECT count(*) FROM core.customer c WHERE c.tenant_id = t.tenant_id) AS customers,
       (SELECT count(*) FROM core.account  a WHERE a.tenant_id = t.tenant_id) AS accounts,
       (SELECT count(*) FROM core.loan     l WHERE l.tenant_id = t.tenant_id) AS loans
FROM platform.tenant t
ORDER BY t.tenant_id;

-- 4. The newer version won: T002 / C00065 should have phone +91-9000000001 ----------
SELECT tenant_id, customer_id, phone, updated_at
FROM core.customer
WHERE tenant_id = 'T002' AND customer_id = 'C00065';

-- 5. The cross-tenant join bug, measured -------------------------------------------
--    Wrong: joins on customer_id only.  Right: joins on tenant_id AND customer_id.
SELECT 'wrong join (customer_id only)' AS query, count(*) AS rows_returned
FROM core.account a JOIN core.customer c ON c.customer_id = a.customer_id
UNION ALL
SELECT 'right join (tenant_id + customer_id)', count(*)
FROM core.account a JOIN core.customer c ON c.tenant_id = a.tenant_id AND c.customer_id = a.customer_id;

-- 6. Row-level security in action ----------------------------------------------------
--    As the owner you see all tenants. Switch to the application role:
SET ROLE app_tenant_user;

SELECT count(*) AS customers_seen_without_tenant FROM core.customer;   -- 0: fail closed

SET app.tenant_id = 'T002';
SELECT tenant_id, count(*) AS customers_seen FROM core.customer GROUP BY tenant_id;  -- only T002

-- Even an explicit filter for another bank returns nothing:
SELECT count(*) AS northwind_rows_seen_by_contoso FROM core.customer WHERE tenant_id = 'T001';

-- And the forgotten-tenant join is now harmless (RLS filters both tables):
SELECT count(*) AS wrong_join_under_rls
FROM core.account a JOIN core.customer c ON c.customer_id = a.customer_id;

RESET app.tenant_id;
RESET ROLE;

-- 7. The data platform's view: etl_reader sees every tenant (read-only) ---------------
SET ROLE etl_reader;
SELECT tenant_id, count(*) AS customers FROM core.customer GROUP BY tenant_id ORDER BY 1;
RESET ROLE;

-- 8. updated_at moves on every update (the basis of incremental loads, Module 8) -----
BEGIN;
  SELECT updated_at AS before FROM core.account WHERE tenant_id = 'T001' AND account_id = 'A000001';
  UPDATE core.account SET current_balance = current_balance + 100
  WHERE tenant_id = 'T001' AND account_id = 'A000001';
  SELECT updated_at AS after FROM core.account WHERE tenant_id = 'T001' AND account_id = 'A000001';
ROLLBACK;   -- nothing is kept

-- 9. The incremental query of Module 8 can use the updated_at index -------------------
--    With only ~600 rows, reading the whole table is cheaper, so the planner
--    chooses a Seq Scan. That's correct! Forbid it for one transaction to see
--    the index plan the query will get when the table has millions of rows.
EXPLAIN
SELECT * FROM core.customer WHERE updated_at > timestamptz '2025-12-01 00:00:00+00';

BEGIN;
  SET LOCAL enable_seqscan = off;
  EXPLAIN
  SELECT * FROM core.customer WHERE updated_at > timestamptz '2025-12-01 00:00:00+00';
ROLLBACK;
