-- =============================================================================
-- Module 5 · 03  Turn on Change Data Capture (CDC)
--
-- Run AFTER the first full load: the lake takes a full snapshot once, then
-- reads only the changes CDC records from that point on (Module 8).
-- Needs db_owner (the server admin has it). Safe to re-run.
-- =============================================================================
SET NOCOUNT ON;
GO
-- 1. On the database: creates the cdc schema and the capture/cleanup jobs
IF NOT EXISTS (SELECT 1 FROM sys.databases WHERE name = DB_NAME() AND is_cdc_enabled = 1)
    EXEC sys.sp_cdc_enable_db;
GO

-- 2. On the table. @supports_net_changes = 1 needs a primary key (we have one:
--    tenant_id + card_txn_id) and adds the "net changes" function.
--    @role_name: only members of cdc_reader (and db_owner) can read the changes.
IF NOT EXISTS (SELECT 1 FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id
               WHERE s.name = 'cards' AND t.name = 'card_transaction' AND t.is_tracked_by_cdc = 1)
    EXEC sys.sp_cdc_enable_table
         @source_schema        = N'cards',
         @source_name          = N'card_transaction',
         @capture_instance     = N'cards_card_transaction',
         @role_name            = N'cdc_reader',
         @supports_net_changes = 1;
GO

-- 3. What did that create?
SELECT d.name AS database_name, d.is_cdc_enabled
FROM sys.databases d WHERE d.name = DB_NAME();

SELECT capture_instance, OBJECT_SCHEMA_NAME(source_object_id) + '.' + OBJECT_NAME(source_object_id) AS source_table,
       supports_net_changes, OBJECT_SCHEMA_NAME(object_id) + '.' + OBJECT_NAME(object_id) AS change_table
FROM cdc.change_tables;
GO
