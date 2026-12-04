# Module 5: Azure SQL Database with CDC, and Cosmos DB

> **Goal:** build FinTrust's two other **source systems**: the **card platform** on **Azure SQL Database** with **Change Data Capture (CDC)** turned on, so the lake can read only what changed; and the **payments event store** on **Azure Cosmos DB for NoSQL**, partitioned by tenant, so you learn how NoSQL data is modelled, loaded and paid for.
> **Time:** theory 1.5–2 hours · lab 1–1.5 hours · **Cost:** free. Both services use their **free offers** (details in 4.1)
> **Hands-on part:** [Module 5 Lab](05-lab-azure-sql-cdc-cosmos-db.md) (step by step, with pictures)
> **Before you start:** Modules 2–4 are done (resource group, Key Vault, and the Module 4 ideas: tenant-first keys, lookup tables, staging and rejects).

> **Azure Free Trial edition.** Unlike Azure PostgreSQL, these two services **work on a Free Trial**: the Azure SQL Database **free offer** and the Cosmos DB **free tier** were created for exactly this kind of learning. Neither one bills when its free allowance runs out: the SQL database **pauses** until next month, and Cosmos DB stays inside the free 1000 RU/s because we only provision 400.

---

## 1. What is it?

FinTrust's banks have three kinds of source data. Module 4 built the first; this module builds the other two.

| Source system | What it holds | Service | Built in |
|---|---|---|---|
| Core banking | Branches, customers, accounts, loans | PostgreSQL (on-premises = your laptop) | Module 4 |
| **Card platform** | Card transactions (swipe, decline, reversal) | **Azure SQL Database** + **CDC** | **Module 5** |
| **Payments event store** | Payment events (UPI, NEFT, bill payments) as JSON | **Azure Cosmos DB for NoSQL** | **Module 5** |

| What we build | Name / detail |
|---|---|
| Azure SQL logical server | `sql-fintrust-dev-<initials>`, SQL admin password from Key Vault, TLS 1.2, one firewall rule |
| Azure SQL database | `sqldb-cards`: **free offer**, General Purpose **serverless**, up to 2 vCores, **AutoPause** when the free allowance is used |
| Schemas and tables | `ref` (5 lookup tables), `cards.card_transaction`, `staging` (raw tables, load log, rejects) |
| CDC | Capture instance `cards_card_transaction`, net changes on, readers in role `cdc_reader` |
| Cosmos DB account | `cosmos-fintrust-dev-<initials>`: **free tier**, Session consistency, one region |
| Database / container | `payments` (400 RU/s shared) / `payment_events`, **partition key `/tenantId`** |
| Access to Cosmos DB | Your Microsoft Entra ID identity with the **Cosmos DB Built-in Data Contributor** role. No account keys |

### Words you'll hear in this module

| Term | Plain-English meaning |
|---|---|
| **Logical server** | The name and login point (`<server>.database.windows.net`) that databases hang under. Not a machine you manage |
| **vCore / serverless** | You pick CPU cores; serverless scales between a minimum and maximum and **pauses** when idle |
| **Free offer (Azure SQL)** | Up to 10 serverless databases per subscription, each with a free monthly allowance of compute and storage |
| **T-SQL** | Microsoft's SQL dialect (SQL Server, Azure SQL, Synapse, Fabric warehouse) |
| **`MERGE`** | One statement that inserts new rows and updates changed ones: T-SQL's upsert |
| **Transaction log** | The database's journal of every change, written before the data pages. CDC reads it |
| **CDC (Change Data Capture)** | A built-in feature that copies every insert, update and delete from the log into **change tables** |
| **LSN (Log Sequence Number)** | The position of a change in the log. Always increasing: the perfect watermark |
| **Capture instance** | CDC's configuration for one table, and the name of its change table and functions |
| **Net changes** | The final state of each changed row over a range of LSNs (one row per key) |
| **NoSQL / document** | Data stored as JSON documents, without a fixed table schema |
| **Container** | Cosmos DB's "table": a set of JSON documents with one partition key |
| **Partition key** | The property Cosmos DB uses to spread and find documents (`/tenantId` here) |
| **Logical / physical partition** | All documents with the same key value / the machine slice that stores several logical partitions |
| **RU (Request Unit)** | Cosmos DB's currency for work: a 1 KB point read costs about 1 RU |
| **RU/s (throughput)** | How many RUs per second you reserve, and pay for. Free tier: the first 1000 RU/s |
| **Point read** | Reading one document by `id` **and** partition key: the cheapest operation |
| **Upsert** | Insert, or replace the document with the same `id` in the same partition |
| **Consistency level** | How fresh a read must be. **Session** = you always see your own writes |
| **Data-plane RBAC** | Roles that control access to the **data** (read/write documents), separate from managing the resource |

---

## 2. Why do we need it? The business problem

The card platform processes **thousands of transactions a minute** for three banks. The lake needs them, but:

- **Copying the whole table every hour** is slow, expensive and gets worse every day.
- **"WHERE updated_at > last run"** (Module 4) misses **deletes** and depends on every writer setting `updated_at`.
- Fraud and dispute teams need **reversals** (updates) and **removals** (deletes) to reach the lake too.

CDC solves this inside the database: every change is recorded from the transaction log, **including deletes and the before-image of updates**, without touching the application.

The payments team has a different problem: events come from many channels, and **each channel's JSON is a bit different** (a new app version adds `channelDevice`, an old one forgets `mode`). A fixed table would reject or lose them. Cosmos DB stores each event as it arrives, scales to huge write rates, and answers "this tenant's events" fast **if** the partition key is right.

---

## 3. Real-world example

A disputed **₹6,419.70 Flipkart payment** at Contoso Bank (`T002/CT0000856`) is **reversed** by the card platform at 11:02.

| Approach | What the lake sees at 12:00 |
|---|---|
| Full copy | The row with status `REVERSED`, after copying all 1,500+ rows again |
| `updated_at` watermark | The new status, **only if** the writer remembered `updated_at` |
| **CDC** | Two change rows at LSN `0x...A1`: **before** `APPROVED`, **after** `REVERSED`, with the commit time. A test transaction **deleted** at 11:05 also arrives, as operation `1` |

In the same hour, the payments service writes a **UPI payment event** for Northwind (`T001`). Cosmos DB stores it in Northwind's **logical partition**. The tenant's mobile app reads "my last payments" with a **single-partition query** for a few RUs, never scanning Contoso's or Fabrikam's data.

---

## 4. Concepts in depth

### 4.1 The free offers, and how they protect you from bills

| | Azure SQL Database free offer | Azure Cosmos DB free tier |
|---|---|---|
| How you get it | `--use-free-limit` when you create a **serverless General Purpose** database | `--enable-free-tier true` when you create the **account** |
| What is free | A monthly allowance of vCore seconds and storage **per database** (up to 10 databases per subscription) | The first **1000 RU/s** and **25 GB** for the account (one free-tier account per subscription) |
| When the allowance is used | Our choice: **AutoPause**, the database pauses until the next month. (The other choice, continue and bill, is never used here) | Anything above 1000 RU/s is billed: we provision **400 RU/s**, so we never go above |
| Check it | `useFreeLimit: true`, `freeLimitExhaustionBehavior: AutoPause` | `enableFreeTier: true` |

The exact allowances can change: check the Azure pricing pages for the current numbers. The **settings** above are what make it free, and `09_verify_sql_cosmos.sh` checks all of them.

> **Serverless pause and resume.** An idle free database pauses after a while. The **first login wakes it**, which takes up to a minute, so the scripts retry. A paused database also pauses CDC: changes made before the pause are captured when it resumes.

### 4.2 Azure SQL: server, database and security

- The **logical server** `sql-fintrust-dev-kn.database.windows.net` holds the login, firewall and TLS settings. The **database** holds the data and the compute (serverless, 2 vCores max).
- **Authentication:** we use the SQL admin login with its password in **Key Vault**, read into `SQLCMDPASSWORD`, never typed. In production you'd use **Microsoft Entra authentication** with managed identities, and no SQL admin for daily work.
- **Network:** public endpoint with **one firewall rule for your current IP**. Never `0.0.0.0–255.255.255.255`. (The special rule `0.0.0.0–0.0.0.0` means "allow Azure services", which is broader than it sounds: avoid it in production.)
- **TLS 1.2** minimum, and encryption at rest (TDE) is on by default.

### 4.3 The card schema: same ideas as Module 4, in T-SQL

| Module 4 (PostgreSQL) | Module 5 (T-SQL) | Note |
|---|---|---|
| `text`, `numeric(18,2)`, `timestamptz` | `varchar`/`nvarchar`, `decimal(18,2)`, `datetime2` | `nvarchar` = Unicode (merchant names). `datetime2` has no time zone: we store **UTC** and say so |
| `PRIMARY KEY (tenant_id, …)` | `CONSTRAINT pk_card_transaction PRIMARY KEY (tenant_id, card_txn_id)` | Tenant first, again |
| Lookup tables + FKs | `ref.merchant_category`, `ref.card_txn_status`, `ref.currency`, `ref.yes_no_flag`, `ref.tenant` | No literal lists of codes in `CHECK`s or procedures |
| `INSERT … ON CONFLICT` | `MERGE … WHEN MATCHED AND (changed) … WHEN NOT MATCHED …` | Idempotent: a second run changes nothing |
| `CREATE TABLE IF NOT EXISTS` | `IF OBJECT_ID('…') IS NULL CREATE TABLE …` | Re-runnable scripts |
| `updated_at` trigger | **No trigger**; writers set `updated_at` | With CDC, a trigger's extra UPDATE would be captured as a second change |

`ref.yes_no_flag` maps the source's `Y`/`N` text to a `bit`. Even that mapping is data, not code.

### 4.4 The load: staging, TRY_CONVERT, first reject reason, MERGE

The CSV goes into `staging.card_transactions_raw` **as text** (every column `nvarchar`), exactly as received. `staging.usp_load_card_transactions` then, **in one transaction**:

1. **Cleans**: `LTRIM(RTRIM())`, `UPPER()` on codes, `NULLIF(…, '')` so empty means NULL.
2. **Converts safely**: `TRY_CONVERT(decimal(18,2), amount)` returns **NULL instead of failing** on `abc`. `TRY_CONVERT(datetime2(0), txn_ts, 120)` accepts only `yyyy-mm-dd hh:mi:ss`.
3. **Finds the first reason** each row can't load with one `CASE`, using `LEFT JOIN`s to the `ref` tables (a missing match = an unknown code).
4. **Rejects both copies of a duplicated key**: you can't know which one is right.
5. **Logs rejects** to `staging.load_reject` with the reason.
6. **MERGEs** the good rows, counting inserts and updates with `OUTPUT $action`.

Why not let the constraints reject rows, as in Module 4? T-SQL has no per-row "try this insert" without a slow loop or cursor. Checking in a set-based `CASE` first, then inserting only clean rows, is the usual pattern, and the **constraints stay as the safety net**. `SET XACT_ABORT ON` makes any unexpected error roll back the whole batch.

Result on the sample file: **1,500 read, 1,497 inserted, 3 rejected** (`amount "abc"`, `amount -1200.00`, empty `merchant_category`). The one row with status `approved` in lower case is **cleaned and loaded**, not rejected.

### 4.5 Change Data Capture: how it works

```
 application ──INSERT/UPDATE/DELETE──▶ cards.card_transaction
                                         │ (every change is written to the transaction log first)
                                         ▼
                                   transaction log
                                         │ capture job, about every 20 seconds
                                         ▼
                     cdc.cards_card_transaction_CT   (the change table)
                                         │
             cdc.fn_cdc_get_all_changes_… / cdc.fn_cdc_get_net_changes_…
                                         ▼
                        ADF / Databricks: "changes after LSN X"   (Module 8)
```

Turning it on is two calls (both in `03_enable_cdc.sql`):

```sql
EXEC sys.sp_cdc_enable_db;                         -- once per database: creates the cdc schema
EXEC sys.sp_cdc_enable_table
     @source_schema = N'cards', @source_name = N'card_transaction',
     @capture_instance = N'cards_card_transaction',
     @role_name = N'cdc_reader',                   -- who may read the changes
     @supports_net_changes = 1;                    -- needs a primary key
```

Every change row has extra columns:

| Column | Meaning |
|---|---|
| `__$start_lsn` | LSN of the **commit**. All rows of one transaction share it |
| `__$seqval` | Order of the changes inside the transaction |
| `__$operation` | `1` delete · `2` insert · `3` update **before** · `4` update **after** |
| `__$update_mask` | Bit mask of the columns an update changed |

**Two ways to read:**

- `fn_cdc_get_all_changes_<instance>(from_lsn, to_lsn, N'all update old')`: every change, including before-images. For audit and history (SCD2 in Module 11).
- `fn_cdc_get_net_changes_<instance>(from_lsn, to_lsn, N'all')`: **one row per key**, its final state in the range. What a lake **MERGE** needs.

**The watermark.** The pipeline saves the **highest LSN it processed** (`sys.fn_cdc_get_max_lsn()` at read time). Next run reads from the LSN **after** it (`sys.fn_cdc_increment_lsn`). LSNs never go down, and there are no clock or time-zone problems. `sys.fn_cdc_map_lsn_to_time` turns an LSN into a commit time for humans.

**Things to know before production:**

| Topic | What to know |
|---|---|
| Latency | The capture job runs about every 20 seconds: changes appear in the change table with that delay |
| Retention | Change rows are cleaned up after **3 days** by default. If the pipeline is down longer, it must take a **new full snapshot** (check `sys.fn_cdc_get_min_lsn` against your watermark) |
| Schema changes | Adding a column isn't captured by the existing capture instance: create a second one, switch readers, drop the old one |
| Initial load | CDC only captures changes **after** it's enabled: take one full snapshot, save the LSN, then read changes |
| Permissions | Enabling needs **db_owner**; reading needs the gating role (`cdc_reader`) and SELECT on the source columns |
| Cost | The change table uses storage and the capture job uses some CPU. On the free tier: tiny |
| Serverless | No capture while paused; the capture scan itself doesn't stop the database from auto-pausing |
| Alternatives | **Change Tracking** (only "which keys changed", no values or history, lighter); `updated_at` watermarks (no deletes); **Fabric mirroring** (managed replica in OneLake) |

### 4.6 Cosmos DB: the resource model

```
account  cosmos-fintrust-dev-kn  (free tier, Session consistency, Central India)
 └─ database  payments            400 RU/s, shared by its containers
     └─ container  payment_events  partition key /tenantId
         ├─ logical partition "T001"  ← all of Northwind's events
         ├─ logical partition "T002"
         └─ logical partition "T003"
```

Cosmos DB has several APIs (NoSQL, MongoDB, Cassandra, Gremlin, Table). **NoSQL** is the native one: JSON documents and a SQL-like query language.

A document must have an **`id`** (unique **within its partition**) and the **partition key property** (`tenantId`). Everything else is up to the writer. Cosmos DB adds system properties: `_rid`, `_etag` (for optimistic concurrency), `_ts` (last-modified time, epoch seconds).

### 4.7 Choosing the partition key

This is the most important NoSQL design decision, and **it can't be changed later** without copying the data into a new container.

| Candidate | Spread of writes | Common queries | Verdict |
|---|---|---|---|
| `/id` | Perfect | "Events of tenant X" becomes cross-partition | Good for pure key-value; bad for us |
| `/tenantId` | Even for 3 similar banks | "Tenant X's events" stays in one partition; tenant isolation | ✅ **Our choice** |
| `/status` | 2–3 values, one huge | Few | ❌ Hot partition |
| `/eventTime` (date) | All of today's writes go to one value | Time ranges | ❌ Hot partition for writes |
| `/tenantId` + `/customerId` (hierarchical) | Even, even with one giant tenant | Tenant and customer queries | The upgrade path when one tenant gets huge |

Rules: **high cardinality**, **even** reads and writes, and in the **filter of most queries**. A logical partition holds at most **20 GB**: if one tenant could exceed that, use a hierarchical key (`/tenantId`, `/customerId`) or a synthetic key.

### 4.8 Request Units: paying for every operation

| Operation (1 KB document) | Typical cost |
|---|---|
| **Point read** (`id` + partition key) | ~1 RU |
| Write / upsert | ~5–6 RU (more with more indexed properties) |
| Query inside **one partition** | A few RU, grows with results scanned |
| **Cross-partition** query | Fans out to every physical partition: several times more, and slower |

The loader prints the RU of each kind so you see it on your data. With **400 RU/s**, loading 601 events at ~6 RU each takes a few seconds. Ask for more than 400 RU/s in one second and Cosmos DB answers **429 Too Many Requests** with a "retry after" time; the SDK retries automatically.

By default **every property is indexed**: great for ad-hoc queries, but it raises the write cost. Production containers often exclude large properties from the indexing policy.

### 4.9 Schema-on-read, idempotency and the "bad" events

The events file has **601 lines** with deliberate problems. Cosmos DB's job is to **store** them; judging them is the **Silver layer's** job (Module 10).

| In the file | What Cosmos DB does | Where it's handled |
|---|---|---|
| `P000056` appears **twice** (same tenant) | **Upsert** keeps one document → **600 documents** | Idempotency here; dedup rules in Silver |
| One `schemaVersion: 2` event with an extra `channelDevice` | Stored as is | Schema drift handled in Silver (Module 10) |
| One event without `mode` | Stored as is | A data-quality rule in Silver |
| Amount `-300` (`P000143`) and `"NaN"` (`P000425`) | Stored as is | Rejected/quarantined in Silver |

Why **upsert** and not insert? Event producers **retry**. With insert, a retry fails with a 409 conflict, or worse, with a generated id, creates a duplicate. With a business `id` and upsert, a retry is harmless.

### 4.10 Access without keys: data-plane RBAC

Every Cosmos DB account has two **primary keys** that can do anything to all data. Pasting one into a script is the classic leak. Instead:

- `08_load_sql_cosmos.sh` gives **your Entra ID identity** the built-in role **Cosmos DB Built-in Data Contributor** (`00000000-0000-0000-0000-000000000002`) on the account, with `az cosmosdb sql role assignment create`.
- The Python script uses `DefaultAzureCredential()`: in Cloud Shell it uses your sign-in. In Module 12 the **Function app's managed identity** gets the same kind of role.
- A new role assignment can take a few minutes to work; the script retries on **403**.
- Production: also turn local (key) authentication **off** (`disableLocalAuth`), so keys can't be used at all.

Note the difference: **Azure RBAC** (Owner, Contributor) manages the **account**; **Cosmos DB data-plane RBAC** grants access to the **documents**. Being Owner of the subscription does **not** let you read documents with Entra ID until you have a data role.

### 4.11 Consistency levels in one table

| Level | You get | Typical use |
|---|---|---|
| Strong | Always the latest committed write | Single-region financial ledgers |
| Bounded staleness | At most K versions / T seconds behind | Global apps that need a known lag |
| **Session** (default, ours) | You always read your own writes; others may lag slightly | Most apps: a user sees their own payment immediately |
| Consistent prefix | Never out of order | Feeds |
| Eventual | Fastest, may be out of order | Counters, likes |

---

## 5. Portal steps (summary)

The lab does it with scripts; the portal equivalent is:

| Resource | Portal path | Key settings |
|---|---|---|
| SQL database | **Create a resource → SQL Database** | New server (SQL authentication), **Apply offer (Preview / free)**, Serverless General Purpose, Local backup redundancy |
| SQL firewall | Server → **Networking** | Public access: selected networks; **Add your client IPv4 address** |
| Cosmos DB | **Create → Azure Cosmos DB for NoSQL** | **Apply Free Tier Discount: Apply**, one region, Session consistency |
| Container | Account → **Data Explorer → New Container** | Database `payments` (shared 400 RU/s), container `payment_events`, partition key `/tenantId` |
| Data role | Not in the portal: CLI only | `az cosmosdb sql role assignment create …` |

---

## 6. Practical implementation

| File | What it does |
|---|---|
| `scripts/azure/07_sql_cosmos.sh` | Creates the SQL server, the free database, the Cosmos DB free-tier account, database and container |
| `scripts/azure/08_load_sql_cosmos.sh` | Firewall for this session, schema, CSV → staging, load, CDC on, Cosmos data role, event upsert |
| `scripts/azure/09_verify_sql_cosmos.sh` | Free settings, partition key, throughput, documents = 600, and `06_verify.sql` |
| `sql/azure_sql/01_schema.sql` | Schemas, lookup tables and rows, `cards.card_transaction`, staging tables |
| `sql/azure_sql/02_load.sql` | `staging.usp_load_tenants`, `staging.usp_load_card_transactions` |
| `sql/azure_sql/03_enable_cdc.sql` | CDC on the database and the table |
| `sql/azure_sql/04_card_activity.sql` | 2 inserts, 1 reversal, 1 delete (something for CDC to capture) |
| `sql/azure_sql/05_read_changes.sql` | All changes, net changes, the watermark |
| `sql/azure_sql/06_verify.sql` | 10 PASS/FAIL checks inside the database |
| `scripts/python/csv_to_sql_inserts.py` | CSV → `INSERT` batches for sqlcmd (standard library only) |
| `scripts/python/load_payment_events.py` | Upserts the events with Entra ID auth, counts per tenant, compares RU |

---

## 7. Explanation: the important lines

**The free database (`07_sql_cosmos.sh`):**

```bash
az sql db create ... --edition GeneralPurpose --family Gen5 --capacity 2 --compute-model Serverless \
  --use-free-limit --free-limit-exhaustion-behavior AutoPause --backup-storage-redundancy Local
```

`--use-free-limit` applies the free offer; `AutoPause` means "pause, never bill" when the allowance is used. Local backup redundancy is the cheapest and enough for dev.

**The password never appears (`08_load_sql_cosmos.sh`):**

```bash
SQLCMDPASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_SQL_ADMIN" --query value -o tsv)
export SQLCMDPASSWORD
sqlcmd -S "tcp:${SQL_SERVER}.database.windows.net,1433" -d "$SQL_DB" -U "$SQL_ADMIN_USER" -b -I -l 60 ...
```

`sqlcmd` reads the password from the environment, so it's not on the command line (where `ps` or shell history could show it). `-b` stops at the first error, `-I` turns on quoted identifiers (required for CDC and indexes), `-l 60` gives a paused database time to wake.

**Safe conversion (`02_load.sql`):**

```sql
TRY_CONVERT(decimal(18,2), LTRIM(RTRIM(r.amount))) AS amount    -- 'abc' → NULL, not an error
...
WHEN c.amount IS NULL THEN N'amount "' + ISNULL(c.amount_raw, N'') + N'" is not a number'
WHEN c.amount <= 0    THEN N'amount ' + CONVERT(nvarchar(30), c.amount) + N' violates ck_card_txn_amount_positive'
WHEN m.merchant_category_code IS NULL THEN N'merchant_category ' + ... + N' is not in ref.merchant_category'
```

The allowed categories come from the `LEFT JOIN` to `ref.merchant_category`, not from a list in the code.

**Idempotent MERGE:**

```sql
WHEN MATCHED AND (tgt.amount <> src.amount OR tgt.status_code <> src.status_code OR ...) THEN UPDATE ...
WHEN NOT MATCHED BY TARGET THEN INSERT ...
OUTPUT $action INTO @merge_actions;
```

Without the `AND (…changed…)`, every re-run would update all 1,497 rows, and CDC would capture 2,994 meaningless change rows.

**Net changes for the lake (`05_read_changes.sql`):**

```sql
SELECT ... FROM cdc.fn_cdc_get_net_changes_cards_card_transaction(@from_lsn, @to_lsn, N'all')
```

**Partition-aware reads (`load_payment_events.py`):**

```python
container.upsert_item(event)                                          # idempotent write
container.read_item(item=event_id, partition_key=tenant)              # point read, ~1 RU
container.query_items("SELECT ...", partition_key=tenant)             # one partition
container.query_items("SELECT ...", enable_cross_partition_query=True)  # all partitions
```

---

## 8. Expected output

`08_load_sql_cosmos.sh`, step 4:

| batch_id | rows_read | rows_inserted | rows_updated | rows_unchanged | rows_rejected |
|---|---|---|---|---|---|
| 1 | 1500 | 1497 | 0 | 0 | 3 |

Rejects: `T003/CT0000224` amount `"abc"` is not a number · `T001/CT0001423` amount `-1200.00` violates `ck_card_txn_amount_positive` · `T001/CT0001465` merchant_category is empty.

Step 7 (Cosmos DB): `upserted : 601 events` · `stored : 600 documents T001=202 T002=204 T003=194` · a note about `P000056`, then the RU table (point read the cheapest, cross-partition the most).

After the card activity, `05_read_changes.sql` shows 5 change rows (insert ×2, update before, update after, delete) and 4 net changes. `09_verify_sql_cosmos.sh` ends with **`Result: 20 passed, 0 failed`** (10 resource and Cosmos checks + 10 database checks).

---

## 9. Common errors

| Message | Cause | Fix |
|---|---|---|
| `Cannot open server ... Client with IP address 'x' is not allowed to access the server` | New Cloud Shell session = new IP | Re-run `08_load_sql_cosmos.sh` (step 1 refreshes the rule), or add your IP in the portal (**Networking**) |
| `Database 'sqldb-cards' on server ... is not currently available` (40613) | Paused serverless database waking up | Wait 30–60 seconds and retry (the script does) |
| Database stays paused, status mentions the free limit | Monthly free allowance used up | It resumes next month. Nothing is billed |
| `Login failed for user 'fintrustsqladmin'` | Wrong secret or SQLCMDPASSWORD not exported | Re-run the script; check the secret exists in Key Vault |
| `'sp_cdc_enable_db' ... permission` / `only db_owner` | Not the admin login | Run as the server admin (the script does) |
| CDC functions return nothing right after the activity | Capture job hasn't run yet | Wait ~30 seconds |
| `An insufficient number of arguments were supplied for ... fn_cdc_get_all_changes_` | Missing `row_filter_option` | Pass `N'all'` or `N'all update old'` |
| `The specified LSN range does not fall within the range of the change table` | Watermark older than retention, or from before CDC was enabled | Take a new full snapshot and restart from `fn_cdc_get_min_lsn` |
| Cosmos DB `403 Forbidden ... does not have required RBAC permissions` | Data role missing or not yet effective | Wait a few minutes (the loader retries 10×), or check `az cosmosdb sql role assignment list` |
| Cosmos DB `429 Too Many Requests` | More than 400 RU/s requested in one second | The SDK retries; for bigger loads, slow down or use bulk mode |
| `Free tier ... already ... in this subscription` | Another account used the free tier | One per subscription: reuse it or delete the other |
| `sqlcmd: command not found` (laptop) | Not installed | Use Cloud Shell, or install **go-sqlcmd** |

---

## 10. Verify the AI

An engineer asked an AI assistant: *"Stream card transactions from Azure SQL to the data lake, and store payment events in Cosmos DB."* It returned:

```sql
-- every hour
SELECT * FROM card_transaction WHERE updated_at > DATEADD(hour, -1, GETDATE());
```

```python
client = CosmosClient(URL, credential="Xk92...AccountKey...==")
container = db.create_container(id="payment_events", partition_key=PartitionKey(path="/eventTime"),
                                offer_throughput=10000)
for e in events:
    e["id"] = str(uuid.uuid4())
    container.create_item(e)
results = container.query_items("SELECT * FROM c WHERE c.tenantId = 'T001'",
                                enable_cross_partition_query=True)
```

It runs. **Find at least seven problems** before opening the answer.

<details>
<summary>Answer (open after trying)</summary>

| # | Problem | Why it matters | Better (this module) |
|---|---|---|---|
| 1 | `updated_at > now - 1 hour` | Misses **deletes**; misses rows if a run is late or a writer forgets `updated_at`; overlaps or gaps at the boundary | CDC with a saved **LSN watermark** |
| 2 | `GETDATE()` | Server-local time vs UTC data: off by hours | `SYSUTCDATETIME()`, or better, LSNs (no clocks) |
| 3 | `SELECT *` | Extracts columns nobody needs; breaks when columns change | Named columns |
| 4 | Account **key in the code** | Full access to all data, leaks via Git | Entra ID + `DefaultAzureCredential` + data-plane role |
| 5 | Partition key `/eventTime` | All current writes go to one hot partition; tenant queries go cross-partition | `/tenantId` (or hierarchical `/tenantId`, `/customerId`) |
| 6 | `offer_throughput=10000` | 10× the free tier: billed every hour, used or not | 400 RU/s shared (free), autoscale in production |
| 7 | `id = uuid4()` | Retries create **duplicates**; the business id is lost | Use the event's own `id` |
| 8 | `create_item` | A retry fails with 409 instead of being harmless | `upsert_item` (idempotent) |
| 9 | Tenant filter with `enable_cross_partition_query=True` | Fans out to every partition: more RU, slower | `partition_key="T001"` |
| 10 | No validation anywhere, and no check that `tenantId` exists | Bad events and documents without a partition key | Store raw, validate in Silver; skip/report events without `id` or `tenantId` |

</details>

Add this exercise to your `ai-log.md`.

---

## 11. Practice assignment

**A. Build** (follow the [lab](05-lab-azure-sql-cdc-cosmos-db.md))

1. Run `08_load_sql_cosmos.sh`, the card activity, `05_read_changes.sql` and `09_verify_sql_cosmos.sh`.

**B. Understand**

2. The load rejected 3 rows but loaded the row with status `approved`. Which line of `02_load.sql` makes the difference, and why is that the right decision?
3. `05_read_changes.sql` shows **5** rows in "all changes" but **4** in "net changes". Which rows collapse, and why does the lake prefer net changes?
4. Run `EXEC staging.usp_load_card_transactions;` a second time. What do `rows_inserted`, `rows_updated` and `rows_unchanged` show? Does CDC capture anything new? Why?
5. The pipeline was down for **5 days**. What happens when it reads from its saved LSN, and what must it do?
6. The file has 601 events but the container has 600 documents. Explain exactly why, and what would happen with `create_item` instead of `upsert_item`.
7. Compare the three RU numbers the loader printed. Why is the cross-partition query the most expensive, and why would it get worse with 300 tenants?
8. A fourth bank, 50× bigger than the others, joins. What goes wrong with `/tenantId`, and what would you change?

**C. Verify the AI**

9. Do section 10, list your problems **before** opening the answer, and add the entry to `ai-log.md`.

**D. Prove it**

10. Paste the `Result:` line of `09_verify_sql_cosmos.sh` and the net-changes output of `05_read_changes.sql`.

When finished, reply with your answers to **2–10** and **"Module 5 done"**.

---

## 12. Interview questions

1. **What is CDC in SQL Server / Azure SQL, and how does it work?**
   A feature that reads the transaction log (capture job, about every 20 s in Azure SQL) and writes every insert, update (before and after) and delete into change tables, exposed through `fn_cdc_get_all_changes_*` and `fn_cdc_get_net_changes_*`, ordered by LSN.

2. **CDC vs Change Tracking vs an `updated_at` watermark?**
   CDC: full history with values, including deletes. Change Tracking: only which keys changed and how, lighter, no history. `updated_at`: simple, no deletes, depends on every writer. Pick by need: history and deletes → CDC.

3. **How do you build an incremental pipeline on CDC?**
   Initial full snapshot and save the max LSN; each run reads net changes from `increment_lsn(saved)` to the current max, MERGEs into the lake (deletes included), then saves the new watermark in the same success path. Check the watermark is still ≥ `fn_cdc_get_min_lsn`, otherwise re-snapshot.

4. **What are CDC's operational risks?**
   Retention (default 3 days) vs pipeline outages, schema changes needing a new capture instance, log growth if capture can't keep up, extra storage, and permissions (db_owner to enable).

5. **How do you choose a Cosmos DB partition key?**
   High cardinality, even read and write distribution, present in the filter of most queries, under 20 GB per logical value. Consider hierarchical keys for skewed tenants. It can't be changed in place.

6. **What is a Request Unit, and how do you reduce RU cost?**
   A normalized unit of CPU, IO and memory. Reduce by point reads, single-partition queries, a tuned indexing policy (exclude unused paths), smaller documents, and the right consistency level.

7. **Provisioned vs autoscale vs serverless throughput in Cosmos DB?**
   Provisioned: fixed RU/s, cheapest for steady load. Autoscale: scales between 10% and max, for variable load. Serverless: pay per request, for low or spiky traffic (no free tier discount).

8. **How do you secure access to Cosmos DB?**
   Microsoft Entra ID with data-plane RBAC and managed identities, local (key) auth disabled, private endpoints or IP firewall, and keys (if any) in Key Vault with rotation.

9. **How do you handle schema drift in JSON events?**
   Store raw (schema-on-read), version the schema in the event (`schemaVersion`), and handle new, missing or wrong fields in the Silver layer with explicit rules and quarantine.

10. **How do you keep a dev environment on Azure free?**
    Free offers (Azure SQL free offer with AutoPause, Cosmos DB free tier under 1000 RU/s), serverless and auto-pause, smallest SKUs, budgets and alerts, and verify the settings with a script.

---

➡️ Next: **Module 6: Azure Data Factory and the self-hosted integration runtime** (connecting the cloud to the on-premises PostgreSQL on your laptop)
