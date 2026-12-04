"""Module 5 lab pictures. Rendered by render.py into docs/images/module-05/."""

from render import portal, terminal

IMAGES = {}

P = '<span class="g">you@Azure</span>:<span class="c">~/banking-saas-data-platform</span>$ '

IMAGES["01-run-load-script"] = terminal("Cloud Shell", P + '''bash scripts/azure/08_load_sql_cosmos.sh
<span class="y">=== 0. Checks ===</span>
ok: sqlcmd, python3, sql-fintrust-dev-kn/sqldb-cards, cosmos-fintrust-dev-kn, Key Vault secret
<span class="y">=== 1. Firewall rule for this Cloud Shell session ===</span>
connected to sqldb-cards   <span class="r">← 1</span>
<span class="y">=== 2. Schema and load procedures ===</span>    ok: 01_schema.sql   ok: 02_load.sql
<span class="y">=== 3. Copy the CSV files into staging ===</span> copied 3 rows · copied 1500 rows
<span class="y">=== 4. Load: staging -> ref.tenant and cards.card_transaction ===</span>
batch_id | rows_read | rows_inserted | rows_updated | rows_unchanged | rows_rejected   <span class="r">← 2</span>
1 | 1500 | 1497 | 0 | 0 | 3
Rejected rows in this load:
T003 | CT0000224 | amount "abc" is not a number
T001 | CT0001423 | amount -1200.00 violates ck_card_txn_amount_positive
T001 | CT0001465 | merchant_category is empty
<span class="y">=== 5. Turn on Change Data Capture ===</span>
database_name | is_cdc_enabled  →  sqldb-cards | 1   <span class="r">← 3</span>
<span class="y">=== 6. Cosmos DB: data role for you ===</span>  created: Cosmos DB Built-in Data Contributor
<span class="y">=== 7. Cosmos DB: upsert the payment events ===</span>
read     : 601 events from datasets/events/payment_events.jsonl
upserted : 601 events, 3,412 RU in total
stored   : 600 documents  T001=202  T002=204  T003=194   <span class="r">← 4</span>
note     : id P000056 appears more than once in the file; upsert kept one document per id
''', "1 The database woke up · 2 1,497 loaded, 3 rejected · 3 CDC on · 4 600 documents, not 601")

IMAGES["02-sql-database-overview"] = portal(
 "Home › rg-fintrust-dev › sql-fintrust-dev-kn › sqldb-cards", "sqldb-cards (sql-fintrust-dev-kn/sqldb-cards) | Overview",
 '''<div class="cols"><div class="nav"><div class="on">Overview</div><div>Access control (IAM)</div><div>Query editor (preview)</div><div class="grp">Settings</div><div>Compute + storage</div><div>Connection strings</div><div class="grp">Data management</div><div>Backups</div></div>
 <div class="main"><table style="width:auto">
 <tr><td><b>Status</b><span class="m">1</span></td><td class="hl"><b>Online</b> (or <b>Paused</b> when idle)</td></tr>
 <tr><td><b>Server name</b></td><td>sql-fintrust-dev-kn.database.windows.net</td></tr>
 <tr><td><b>Pricing tier</b><span class="m">2</span></td><td class="hl">General Purpose - Serverless: Standard-series (Gen5), 2 vCores</td></tr>
 <tr><td><b>Free offer</b><span class="m">3</span></td><td class="hl">Applied · when the free limit is reached: <b>Auto-pause the database until next month</b></td></tr>
 <tr><td><b>Backup storage redundancy</b></td><td>Locally-redundant</td></tr></table>
 <div class="note">The <b>Free amount remaining</b> tile shows how many free vCore seconds and GB are left this month.<br>
 A paused database wakes up on the first connection (up to a minute).</div></div></div>''',
 "1 Online or Paused · 2 Serverless, 2 vCores · 3 Free offer with auto-pause: no bill")

IMAGES["03-sql-networking"] = portal(
 "Home › sql-fintrust-dev-kn › Networking", "sql-fintrust-dev-kn | Networking",
 '''<div class="field"><span class="l">Public network access</span><span class="dot"></span>&nbsp;Disable&nbsp;&nbsp;<span class="dot on"></span>&nbsp;Selected networks</div>
 <h2>Firewall rules</h2>
 <table class="hl" style="width:1000px"><tr><th>Rule name</th><th>Start IPv4 address</th><th>End IPv4 address</th></tr>
 <tr><td>cloudshell</td><td>20.xx.xx.xx</td><td>20.xx.xx.xx</td></tr></table><span class="m">1</span>
 <div style="margin-top:12px"><span class="btn2">+ Add your client IPv4 address (49.xx.xx.xx)</span><span class="m">2</span></div>
 <div class="field"><span class="l">Allow Azure services…</span><span class="chk" style="background:#fff"></span>&nbsp;unticked<span class="m">3</span></div>
 <div class="note">One rule per IP. Step 4 (optional) adds your laptop's IP for DBeaver.<br>
 Never add 0.0.0.0 – 255.255.255.255, and keep <b>Allow Azure services</b> off.</div>''',
 "1 The Cloud Shell rule · 2 Your laptop (optional) · 3 Keep Azure-services access off")

IMAGES["04-card-activity"] = terminal("Cloud Shell", P + '''bash scripts/azure/sql_run.sh sql/azure_sql/04_card_activity.sql
tenant_id | card_txn_id | status_code | amount | updated_at
T001 | CT0009001 | APPROVED | 1849.50 | 2026-12-05 10:15:42.118   <span class="r">← 1 inserted</span>
T003 | CT0009002 | APPROVED | 6230.00 | 2026-12-05 10:15:42.118   <span class="r">← 1 inserted</span>
T002 | CT0000856 | REVERSED | 6419.70 | 2026-12-05 10:15:42.165   <span class="r">← 2 updated</span>
                                                     <span class="r">← 3 CT0000649 is gone (deleted)</span>
''' + P + '''sleep 30   <span class="d"># the CDC capture job runs about every 20 seconds</span>   <span class="r">← 4</span>
''' + P, "1 Two new rows · 2 The reversal · 3 The deleted row doesn't appear · 4 Wait before reading the changes")

IMAGES["05-read-changes"] = terminal("Cloud Shell", P + '''bash scripts/azure/sql_run.sh sql/azure_sql/05_read_changes.sql
start_lsn | operation | tenant_id | card_txn_id | status_code | amount   <span class="r">← 1 all changes</span>
0x0000002B000004D80003 | insert | T001 | CT0009001 | APPROVED | 1849.50
0x0000002B000004D80003 | insert | T003 | CT0009002 | APPROVED | 6230.00
0x0000002B000004E00004 | update (before) | T002 | CT0000856 | APPROVED | 6419.70
0x0000002B000004E00004 | update (after) | T002 | CT0000856 | REVERSED | 6419.70
0x0000002B000004E80003 | delete | T001 | CT0000649 | DECLINED | 20416.93

net_operation | tenant_id | card_txn_id | status_code | amount   <span class="r">← 2 net changes</span>
delete | T001 | CT0000649 | DECLINED | 20416.93
insert | T001 | CT0009001 | APPROVED | 1849.50
update | T002 | CT0000856 | REVERSED | 6419.70
insert | T003 | CT0009002 | APPROVED | 6230.00

high_watermark_lsn | committed_at   <span class="r">← 3 watermark</span>
0x0000002B000004E80003 | 2026-12-05 10:15:42.167
''', "1 Five change rows, before and after of the update · 2 One row per key · 3 The LSN to save")

IMAGES["06-cosmos-data-explorer"] = portal(
 "Home › cosmos-fintrust-dev-kn › Data Explorer", "cosmos-fintrust-dev-kn | Data Explorer",
 '''<div class="cols"><div class="nav"><div class="grp">NOSQL API</div><div>▾ payments <span class="muted">(400 RU/s)</span></div><div>&nbsp;&nbsp;▾ payment_events</div><div class="on">&nbsp;&nbsp;&nbsp;&nbsp;Items<span class="m">1</span></div><div>&nbsp;&nbsp;&nbsp;&nbsp;Scale &amp; Settings</div></div>
 <div class="main"><div class="field"><span class="input" style="min-width:600px">SELECT * FROM c</span>&nbsp;<span class="btn2">Edit Filter</span></div>
 <table style="width:auto" class="hl"><tr><th>id</th><th>/tenantId</th></tr>
 <tr><td>P000001</td><td>T002</td></tr><tr><td>P000002</td><td>T002</td></tr><tr><td>P000003</td><td>T003</td></tr><tr><td class="muted">…</td><td class="muted">…</td></tr></table><span class="m">2</span>
 <pre style="background:#f7f7f7;border:1px solid #e1e1e1;padding:10px 16px;font-size:14px;margin-top:10px">{ "id": "P000419", "tenantId": "T003", "eventType": "PaymentCompleted",
  "paymentType": "BILL_PAYMENT", "amount": { "value": 7964.3, "currency": "INR" },
  "mode": "NETBANKING", "status": "SUCCESS", "schemaVersion": 1,
  "_rid": "…", "_etag": "…", "_ts": 1796465742 }</pre><span class="m">3</span></div></div>''',
 "1 Items in payment_events · 2 The partition key column /tenantId · 3 Your JSON plus system properties _rid, _etag, _ts")

IMAGES["07-cosmos-query-stats"] = portal(
 "Home › cosmos-fintrust-dev-kn › Data Explorer › New SQL Query", "Query 1",
 '''<div class="field"><span class="input" style="min-width:900px;font-family:monospace">SELECT c.id, c.amount.value, c.mode FROM c WHERE c.tenantId = "T001" AND c.status = "SUCCESS"</span><span class="m">1</span></div>
 <div style="margin:10px 0"><span class="btn">Execute Query</span>&nbsp;&nbsp;<span class="btn2">Results</span> <span class="btn2" style="border:2px solid #0f6cbd">Query Stats</span><span class="m">2</span></div>
 <table style="width:auto"><tr><th>Metric</th><th>Value</th></tr>
 <tr class="hl"><td><b>Request Charge</b></td><td><b>about 12 RUs</b> (yours will differ)</td></tr>
 <tr><td>Retrieved document count</td><td>180</td></tr><tr><td>Output document count</td><td>180</td></tr>
 <tr><td>Index hit document count</td><td>180</td></tr></table><span class="m">3</span>
 <div class="note">The filter on <b>tenantId</b> lets Cosmos DB go to one logical partition.<br>
 Remove it (<code>WHERE c.status = "SUCCESS"</code>) and compare the Request Charge.</div>''',
 "1 Filter on the partition key · 2 Open Query Stats · 3 The cost in Request Units")

IMAGES["08-verify"] = terminal("Cloud Shell", P + '''bash scripts/azure/09_verify_sql_cosmos.sh
Checking Module 5: sql-fintrust-dev-kn/sqldb-cards and cosmos-fintrust-dev-kn

PASS  database sqldb-cards exists
PASS  free offer on (useFreeLimit)
PASS  when the free allowance is used: AutoPause
PASS  serverless compute
PASS  minimum TLS 1.2
PASS  firewall: no rule open to the whole internet
PASS  Cosmos DB free tier
PASS  container partition key /tenantId
PASS  database throughput 400 RU/s (inside the free 1000)
PASS  payment events stored (601 lines, 1 duplicate id)
PASS  schemas ref, cards, staging
PASS  lookup tables in ref
PASS  tenants
PASS  rows rejected in the latest load
PASS  primary key is (tenant_id, card_txn_id)
PASS  CDC enabled on the database
PASS  CDC tracks cards.card_transaction
PASS  capture instance supports net changes
PASS  card transactions now (1497 loaded + 2 new - 1 deleted)
PASS  CDC captured the activity (2 inserts, 1 update, 1 delete)

Result: 20 passed, 0 failed   <span class="r">← 1</span>
''', "1 Goal: 0 failed")
