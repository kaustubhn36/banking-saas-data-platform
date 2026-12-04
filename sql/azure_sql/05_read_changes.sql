-- =============================================================================
-- Module 5 · 05  Read what CDC captured
--
-- The capture job reads the transaction log about every 20 seconds, so wait
-- ~30 seconds after 04_card_activity.sql. (If the free database auto-paused,
-- CDC catches up when it resumes.)
--
-- __$operation:  1 = delete · 2 = insert · 3 = update, BEFORE · 4 = update, AFTER
-- __$start_lsn:  the Log Sequence Number of the transaction. LSNs only go up,
--                so "everything after the last LSN I read" is a perfect watermark.
-- =============================================================================
SET NOCOUNT ON;
GO
-- 1. ALL changes, including the before-image of each update -----------------
DECLARE @from_lsn binary(10) = sys.fn_cdc_get_min_lsn('cards_card_transaction');
DECLARE @to_lsn   binary(10) = sys.fn_cdc_get_max_lsn();

SELECT CONVERT(varchar(22), __$start_lsn, 1) AS start_lsn,
       CASE __$operation WHEN 1 THEN 'delete' WHEN 2 THEN 'insert'
                         WHEN 3 THEN 'update (before)' WHEN 4 THEN 'update (after)' END AS operation,
       tenant_id, card_txn_id, status_code, amount
FROM cdc.fn_cdc_get_all_changes_cards_card_transaction(@from_lsn, @to_lsn, N'all update old')
ORDER BY __$start_lsn, __$seqval, __$operation;
GO

-- 2. NET changes: the final state of each changed row (what a lake MERGE needs)
DECLARE @from_lsn binary(10) = sys.fn_cdc_get_min_lsn('cards_card_transaction');
DECLARE @to_lsn   binary(10) = sys.fn_cdc_get_max_lsn();

SELECT CASE __$operation WHEN 1 THEN 'delete' WHEN 2 THEN 'insert' WHEN 4 THEN 'update' END AS net_operation,
       tenant_id, card_txn_id, status_code, amount
FROM cdc.fn_cdc_get_net_changes_cards_card_transaction(@from_lsn, @to_lsn, N'all')
ORDER BY tenant_id, card_txn_id;
GO

-- 3. Watermark: the LSN to save, and the time it corresponds to --------------
SELECT CONVERT(varchar(22), sys.fn_cdc_get_max_lsn(), 1)              AS high_watermark_lsn,
       sys.fn_cdc_map_lsn_to_time(sys.fn_cdc_get_max_lsn())           AS committed_at;
GO
