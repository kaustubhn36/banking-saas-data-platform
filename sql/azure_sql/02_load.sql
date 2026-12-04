-- =============================================================================
-- Module 5 · 02  Load procedure: staging (raw text) -> cards.card_transaction
--
--   EXEC staging.usp_load_card_transactions;
--
-- Set-based, in one transaction:
--   1. Clean each raw row (trim, upper-case codes, TRY_CONVERT types).
--   2. Give every row the FIRST reason it can't be loaded, if any. The allowed
--      codes come from the ref.* lookup tables, never from literals.
--   3. Log rejected rows in staging.load_reject.
--   4. MERGE the good rows: insert new keys, update changed rows, skip identical
--      ones. Running it twice changes nothing (idempotent).
-- =============================================================================
SET NOCOUNT ON;
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO
CREATE OR ALTER PROCEDURE staging.usp_load_tenants
AS
BEGIN
    SET NOCOUNT ON;
    MERGE ref.tenant AS t
    USING (SELECT DISTINCT UPPER(LTRIM(RTRIM(tenant_id))) AS tenant_id, LTRIM(RTRIM(tenant_name)) AS tenant_name
           FROM staging.tenants_raw
           WHERE NULLIF(LTRIM(RTRIM(tenant_id)), '') IS NOT NULL) AS s
    ON t.tenant_id = s.tenant_id
    WHEN MATCHED AND t.tenant_name <> s.tenant_name THEN UPDATE SET tenant_name = s.tenant_name
    WHEN NOT MATCHED THEN INSERT (tenant_id, tenant_name) VALUES (s.tenant_id, s.tenant_name);
END;
GO

CREATE OR ALTER PROCEDURE staging.usp_load_card_transactions
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;           -- any error rolls the whole load back
    DECLARE @batch_id int, @merge_actions TABLE (action nvarchar(10));

    BEGIN TRANSACTION;
    INSERT INTO staging.load_batch (rows_read) SELECT COUNT(*) FROM staging.card_transactions_raw;
    SET @batch_id = SCOPE_IDENTITY();

    -- 1. clean ---------------------------------------------------------------
    SELECT
        NULLIF(UPPER(LTRIM(RTRIM(r.tenant_id))), '')          AS tenant_id,
        NULLIF(UPPER(LTRIM(RTRIM(r.card_txn_id))), '')        AS card_txn_id,
        NULLIF(UPPER(LTRIM(RTRIM(r.card_id))), '')            AS card_id,
        NULLIF(UPPER(LTRIM(RTRIM(r.customer_id))), '')        AS customer_id,
        r.txn_ts                                              AS txn_ts_raw,
        TRY_CONVERT(datetime2(0), LTRIM(RTRIM(r.txn_ts)), 120) AS txn_ts,   -- style 120 = yyyy-mm-dd hh:mi:ss
        NULLIF(LTRIM(RTRIM(r.merchant_name)), '')             AS merchant_name,
        NULLIF(UPPER(LTRIM(RTRIM(r.merchant_category))), '')  AS merchant_category_code,
        r.amount                                              AS amount_raw,
        TRY_CONVERT(decimal(18,2), LTRIM(RTRIM(r.amount)))    AS amount,
        NULLIF(UPPER(LTRIM(RTRIM(r.currency))), '')           AS currency_code,
        NULLIF(LTRIM(RTRIM(r.city)), '')                      AS city,
        NULLIF(UPPER(LTRIM(RTRIM(r.status))), '')             AS status_code,
        NULLIF(UPPER(LTRIM(RTRIM(r.is_international))), '')   AS is_international_code
    INTO #clean
    FROM staging.card_transactions_raw r;

    -- 2. first reason each row can't be loaded (NULL = good row) ----------------
    SELECT c.*, f.flag_value AS is_international,
        CASE
          WHEN c.tenant_id IS NULL                       THEN N'tenant_id is empty'
          WHEN t.tenant_id IS NULL                       THEN N'tenant ' + c.tenant_id + N' is not in ref.tenant'
          WHEN c.card_txn_id IS NULL                     THEN N'card_txn_id is empty'
          WHEN c.card_id IS NULL OR c.customer_id IS NULL THEN N'card_id or customer_id is empty'
          WHEN c.txn_ts IS NULL                          THEN N'txn_ts "' + ISNULL(c.txn_ts_raw, N'') + N'" is not yyyy-MM-dd HH:mm:ss'
          WHEN c.amount IS NULL                          THEN N'amount "' + ISNULL(c.amount_raw, N'') + N'" is not a number'
          WHEN c.amount <= 0                             THEN N'amount ' + CONVERT(nvarchar(30), c.amount) + N' violates ck_card_txn_amount_positive'
          WHEN c.merchant_category_code IS NULL          THEN N'merchant_category is empty'
          WHEN m.merchant_category_code IS NULL          THEN N'merchant_category ' + c.merchant_category_code + N' is not in ref.merchant_category'
          WHEN cu.currency_code IS NULL                  THEN N'currency ' + ISNULL(c.currency_code, N'(empty)') + N' is not in ref.currency'
          WHEN s.status_code IS NULL                     THEN N'status ' + ISNULL(c.status_code, N'(empty)') + N' is not in ref.card_txn_status'
          WHEN f.flag_code IS NULL                       THEN N'is_international ' + ISNULL(c.is_international_code, N'(empty)') + N' is not in ref.yes_no_flag'
          WHEN c.merchant_name IS NULL OR c.city IS NULL THEN N'merchant_name or city is empty'
        END AS reject_reason
    INTO #checked
    FROM #clean c
    LEFT JOIN ref.tenant            t  ON t.tenant_id = c.tenant_id
    LEFT JOIN ref.merchant_category m  ON m.merchant_category_code = c.merchant_category_code
    LEFT JOIN ref.currency          cu ON cu.currency_code = c.currency_code
    LEFT JOIN ref.card_txn_status   s  ON s.status_code = c.status_code
    LEFT JOIN ref.yes_no_flag       f  ON f.flag_code = c.is_international_code;

    -- a key that appears twice in one file can't be loaded safely: reject both copies
    UPDATE ch SET reject_reason = N'card_txn_id appears more than once in this file'
    FROM #checked ch
    WHERE ch.reject_reason IS NULL
      AND EXISTS (SELECT 1 FROM #checked d
                  WHERE d.tenant_id = ch.tenant_id AND d.card_txn_id = ch.card_txn_id
                  GROUP BY d.tenant_id, d.card_txn_id HAVING COUNT(*) > 1);

    -- 3. log the rejects ---------------------------------------------------------
    INSERT INTO staging.load_reject (batch_id, tenant_id, business_key, reason)
    SELECT @batch_id, tenant_id, card_txn_id, reject_reason FROM #checked WHERE reject_reason IS NOT NULL;

    -- 4. merge the good rows -------------------------------------------------------
    MERGE cards.card_transaction AS tgt
    USING (SELECT * FROM #checked WHERE reject_reason IS NULL) AS src
       ON tgt.tenant_id = src.tenant_id AND tgt.card_txn_id = src.card_txn_id
    WHEN MATCHED AND (   tgt.card_id <> src.card_id OR tgt.customer_id <> src.customer_id
                      OR tgt.txn_ts <> src.txn_ts OR tgt.merchant_name <> src.merchant_name
                      OR tgt.merchant_category_code <> src.merchant_category_code
                      OR tgt.amount <> src.amount OR tgt.currency_code <> src.currency_code
                      OR tgt.city <> src.city OR tgt.status_code <> src.status_code
                      OR tgt.is_international <> src.is_international) THEN
        UPDATE SET card_id = src.card_id, customer_id = src.customer_id, txn_ts = src.txn_ts,
                   merchant_name = src.merchant_name, merchant_category_code = src.merchant_category_code,
                   amount = src.amount, currency_code = src.currency_code, city = src.city,
                   status_code = src.status_code, is_international = src.is_international,
                   updated_at = sysutcdatetime()
    WHEN NOT MATCHED BY TARGET THEN
        INSERT (tenant_id, card_txn_id, card_id, customer_id, txn_ts, merchant_name,
                merchant_category_code, amount, currency_code, city, status_code, is_international)
        VALUES (src.tenant_id, src.card_txn_id, src.card_id, src.customer_id, src.txn_ts, src.merchant_name,
                src.merchant_category_code, src.amount, src.currency_code, src.city, src.status_code, src.is_international)
    OUTPUT $action INTO @merge_actions;

    UPDATE staging.load_batch SET
        rows_inserted  = (SELECT COUNT(*) FROM @merge_actions WHERE action = N'INSERT'),
        rows_updated   = (SELECT COUNT(*) FROM @merge_actions WHERE action = N'UPDATE'),
        rows_rejected  = (SELECT COUNT(*) FROM #checked WHERE reject_reason IS NOT NULL)
    WHERE batch_id = @batch_id;
    UPDATE staging.load_batch
       SET rows_unchanged = rows_read - rows_inserted - rows_updated - rows_rejected
     WHERE batch_id = @batch_id;
    COMMIT TRANSACTION;

    SELECT batch_id, rows_read, rows_inserted, rows_updated, rows_unchanged, rows_rejected
    FROM staging.load_batch WHERE batch_id = @batch_id;
END;
GO
