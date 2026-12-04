-- =============================================================================
-- Module 5 · 04  Simulate a few minutes of card-platform activity
--
-- The card application would do this all day. We do it by hand so CDC has
-- something to capture: 2 new transactions, 1 reversal (an UPDATE), and
-- 1 deletion of a test transaction. Codes come from the ref tables.
-- Run once; running it again only repeats the UPDATE (a second reversal of
-- the same row changes nothing) and finds nothing new to insert or delete.
-- =============================================================================
SET NOCOUNT ON;
GO
DECLARE @approved varchar(20) = (SELECT status_code FROM ref.card_txn_status WHERE status_code = 'APPROVED');
DECLARE @reversed varchar(20) = (SELECT status_code FROM ref.card_txn_status WHERE status_code = 'REVERSED');
DECLARE @inr      char(3)     = (SELECT currency_code FROM ref.currency WHERE currency_code = 'INR');
DECLARE @no       bit         = (SELECT flag_value FROM ref.yes_no_flag WHERE flag_code = 'N');

-- INSERT: two new card payments arrive
INSERT INTO cards.card_transaction
    (tenant_id, card_txn_id, card_id, customer_id, txn_ts, merchant_name, merchant_category_code,
     amount, currency_code, city, status_code, is_international)
SELECT v.tenant_id, v.card_txn_id, v.card_id, v.customer_id, CONVERT(datetime2(0), sysutcdatetime()),
       v.merchant_name, v.category, v.amount, @inr, v.city, @approved, @no
FROM (VALUES
    ('T001', 'CT0009001', 'CARD0010001', 'C00001', N'BigBasket', 'GROCERY', 1849.50, N'Pune'),
    ('T003', 'CT0009002', 'CARD0030001', 'C00401', N'IndiGo',    'TRAVEL',  6230.00, N'Hyderabad')
) AS v(tenant_id, card_txn_id, card_id, customer_id, merchant_name, category, amount, city)
WHERE NOT EXISTS (SELECT 1 FROM cards.card_transaction t
                  WHERE t.tenant_id = v.tenant_id AND t.card_txn_id = v.card_txn_id);

-- UPDATE: Contoso reverses a disputed payment (writers set updated_at themselves)
UPDATE cards.card_transaction
   SET status_code = @reversed, updated_at = sysutcdatetime()
 WHERE tenant_id = 'T002' AND card_txn_id = 'CT0000856' AND status_code <> @reversed;

-- DELETE: a test transaction is removed from Northwind
DELETE FROM cards.card_transaction
 WHERE tenant_id = 'T001' AND card_txn_id = 'CT0000649';

SELECT tenant_id, card_txn_id, status_code, amount, updated_at
FROM cards.card_transaction
WHERE card_txn_id IN ('CT0009001', 'CT0009002', 'CT0000856', 'CT0000649')
ORDER BY card_txn_id;
GO
