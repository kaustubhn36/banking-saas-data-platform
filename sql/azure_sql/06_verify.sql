-- =============================================================================
-- Module 5 · 06  Verify the card platform database. Read-only.
-- One PASS/FAIL row per check, then the totals. Goal: 0 failed.
-- Checks 9-10 expect 04_card_activity.sql to have run (and ~30 seconds to pass).
-- =============================================================================
SET NOCOUNT ON;
DECLARE @r TABLE (n int, check_name nvarchar(100), found nvarchar(100), expected nvarchar(100));
DECLARE @latest int = (SELECT MAX(batch_id) FROM staging.load_batch);

INSERT INTO @r VALUES
 (1, N'schemas ref, cards, staging',
     (SELECT CONVERT(nvarchar(10), COUNT(*)) FROM sys.schemas WHERE name IN ('ref','cards','staging')), N'3'),
 (2, N'lookup tables in ref',
     (SELECT CONVERT(nvarchar(10), COUNT(*)) FROM sys.tables WHERE SCHEMA_NAME(schema_id) = 'ref'), N'5'),
 (3, N'tenants', (SELECT CONVERT(nvarchar(10), COUNT(*)) FROM ref.tenant), N'3'),
 (4, N'rows rejected in the latest load',
     (SELECT CONVERT(nvarchar(10), COUNT(*)) FROM staging.load_reject WHERE batch_id = @latest), N'3'),
 (5, N'primary key is (tenant_id, card_txn_id)',
     (SELECT STRING_AGG(c.name, ',') WITHIN GROUP (ORDER BY ic.key_ordinal)
      FROM sys.indexes i JOIN sys.index_columns ic ON ic.object_id = i.object_id AND ic.index_id = i.index_id
      JOIN sys.columns c ON c.object_id = ic.object_id AND c.column_id = ic.column_id
      WHERE i.object_id = OBJECT_ID('cards.card_transaction') AND i.is_primary_key = 1), N'tenant_id,card_txn_id'),
 (6, N'CDC enabled on the database',
     (SELECT CONVERT(nvarchar(10), is_cdc_enabled) FROM sys.databases WHERE name = DB_NAME()), N'1'),
 (7, N'CDC tracks cards.card_transaction',
     (SELECT CONVERT(nvarchar(10), is_tracked_by_cdc) FROM sys.tables WHERE object_id = OBJECT_ID('cards.card_transaction')), N'1'),
 (8, N'capture instance supports net changes',
     (SELECT CONVERT(nvarchar(10), supports_net_changes) FROM cdc.change_tables WHERE capture_instance = 'cards_card_transaction'), N'1'),
 (9, N'card transactions now (1497 loaded + 2 new - 1 deleted)',
     (SELECT CONVERT(nvarchar(10), COUNT(*)) FROM cards.card_transaction), N'1498'),
 (10, N'CDC captured the activity (2 inserts, 1 update, 1 delete)',
     (SELECT CONVERT(nvarchar(10), COUNT(*)) FROM cdc.cards_card_transaction_CT WHERE __$operation IN (1, 2, 4)), N'4');

SELECT CASE WHEN found = expected THEN 'PASS' ELSE 'FAIL' END AS status, check_name,
       CASE WHEN found = expected THEN found ELSE ISNULL(found, N'nothing') + N'  (expected ' + expected + N')' END AS result
FROM @r ORDER BY n;

SELECT SUM(CASE WHEN found = expected THEN 1 ELSE 0 END) AS passed,
       SUM(CASE WHEN found = expected THEN 0 ELSE 1 END) AS failed
FROM @r;
