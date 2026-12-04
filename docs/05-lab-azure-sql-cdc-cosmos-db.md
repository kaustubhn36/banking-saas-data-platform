# Module 5 Lab: Azure SQL with CDC, and Cosmos DB, Step by Step

> **Who is this for?** Complete beginners. Follow the steps in order, one at a time.
> **Time:** about 1–1.5 hours · **Cost:** free. Both services use their **free offers**, and neither bills when the allowance runs out.
> **Theory first?** CDC, LSNs, partition keys and Request Units are explained in [Module 5](05-azure-sql-cdc-cosmos-db.md). This page is only the hands-on part.
> **Before you start:** Modules 2–4 are done, and `07_sql_cosmos.sh` created both services (Step 1 checks this).

## How to read the pictures

The pictures are **simplified illustrations**, not real screenshots, so your screen may look a little different. The **commands and outputs are the same** (LSNs, times and RU numbers will differ).

| Symbol | Meaning |
|---|---|
| 🔴 **1**, **2**, **3** | Red numbered circles: look at or do that, in that order |
| ✅ **Check** | What you should see when the step worked |
| ⚠️ **If it fails** | The most common problem and the fix |
| 🔒 **Secret** | Never screenshot, paste into chat, or commit this value |

---

## Progress checklist

- [ ] Step 1: Get the latest project and check the two services
- [ ] Step 2: Look at both services in the portal
- [ ] Step 3: Load Azure SQL and Cosmos DB (one script)
- [ ] Step 4: Look around the card database
- [ ] Step 5: Simulate card activity
- [ ] Step 6: Read what CDC captured
- [ ] Step 7: Explore the payment events in Cosmos DB
- [ ] Step 8: Run the verification
- [ ] Step 9 (optional): Connect DBeaver to Azure SQL
- [ ] Step 10: Verify the AI, then report back

---

## Step 1: Get the latest project and check the two services

Open **Cloud Shell** (Bash) at **portal.azure.com** and run:

```bash
cd ~/banking-saas-data-platform
git pull
ls sql/azure_sql scripts/azure
```

✅ **Check:** `sql/azure_sql` has `01_schema.sql` … `06_verify.sql`, and `scripts/azure` has `07_sql_cosmos.sh`, `08_load_sql_cosmos.sh`, `09_verify_sql_cosmos.sh` and `sql_run.sh`.

You already ran `07_sql_cosmos.sh`. Running it again is safe (everything shows `exists`), and it's a quick way to see the settings:

```bash
CONFIRM=yes bash scripts/azure/07_sql_cosmos.sh
```

✅ **Check:** `freeLimit True`, `whenExhausted AutoPause`, `freeTier True`, and `exists : container payment_events`.

---

## Step 2: Look at both services in the portal

1. Search **SQL databases** → open **sqldb-cards**.

![SQL database overview](images/module-05/02-sql-database-overview.png)

✅ **Check:** pricing tier **General Purpose - Serverless**, and the **free offer** applied with auto-pause (🔴 3). Status can be **Paused**: that's normal when nobody has used it for a while.

2. Open the **server** (`sql-fintrust-dev-kn`) → **Security → Networking**.

![SQL server networking](images/module-05/03-sql-networking.png)

✅ **Check:** one rule called `cloudshell`, and **no** rule `0.0.0.0 – 255.255.255.255`.

3. Search **Azure Cosmos DB** → open **cosmos-fintrust-dev-kn** → **Data Explorer**. Expand **payments → payment_events → Items**: it's empty for now.

---

## Step 3: Load Azure SQL and Cosmos DB (one script)

Read the script first (`code scripts/azure/08_load_sql_cosmos.sh` opens the Cloud Shell editor). It:

1. refreshes the firewall rule for **this** Cloud Shell session (each new session has a new IP), and wakes the database;
2. creates the schema (`01_schema.sql`) and the load procedures (`02_load.sql`);
3. copies `tenants.csv` and `card_transactions.csv` into staging tables, as text;
4. runs the load: clean, check, log rejects, `MERGE`;
5. turns on **CDC** (`03_enable_cdc.sql`);
6. gives **you** the Cosmos DB data role (no account keys anywhere);
7. installs the Python SDK once, and **upserts** the 601 payment events.

The SQL password is read from Key Vault into `SQLCMDPASSWORD`: 🔒 never typed, shown or saved.

```bash
bash scripts/azure/08_load_sql_cosmos.sh
```

![Run the load script](images/module-05/01-run-load-script.png)

✅ **Check:**

| batch_id | rows_read | rows_inserted | rows_updated | rows_unchanged | rows_rejected |
|---|---|---|---|---|---|
| 1 | 1500 | 1497 | 0 | 0 | 3 |

- The 3 rejects: `CT0000224` (amount `abc`), `CT0001423` (amount `-1200.00`), `CT0001465` (empty category).
- `is_cdc_enabled` = `1`.
- Cosmos DB: `stored : 600 documents T001=202 T002=204 T003=194`, then the **RU table**. Write down the three RU numbers: question 7 of the assignment uses them.

⚠️ **If it fails:**

| Message | What to do |
|---|---|
| `database is waking up (n/6)` and then it continues | Normal: the free database was paused |
| `Can't connect to sqldb-cards` after 6 tries | Wait a minute and run it again. If the portal shows the free allowance is used up, it stays paused until next month (no bill) |
| `Client with IP address ... is not allowed` | Run the script again: step 1 updates the rule |
| `waiting for the Cosmos DB data role to take effect (n/10)` | Normal for a few minutes after the role is created |
| `403 ... does not have required RBAC permissions` after 10 tries | Run the script again in 5 minutes: the role exists, it just took longer |
| `pip ... error` | Run `pip install --user azure-cosmos azure-identity` and paste the message if it still fails |

---

## Step 4: Look around the card database

Open an interactive session (the helper reads the password from Key Vault for you):

```bash
bash scripts/azure/sql_run.sh
```

In `sqlcmd`, type a query, then **`GO`** on its own line to run it:

```sql
SELECT tenant_id, COUNT(*) AS transactions, SUM(amount) AS total_inr
FROM cards.card_transaction GROUP BY tenant_id ORDER BY tenant_id;
GO
SELECT * FROM staging.load_reject;
GO
SELECT status_code, COUNT(*) AS n FROM cards.card_transaction GROUP BY status_code;
GO
```

✅ **Check:** T001 **478**, T002 **521**, T003 **498** transactions (1,497 in total); 3 rejects; statuses only `APPROVED` and `DECLINED`. The lower-case `approved` row was cleaned to `APPROVED`.

Still in `sqlcmd`, run the load a second time, then leave:

```sql
EXEC staging.usp_load_card_transactions;
GO
:quit
```

✅ **Check:** batch 2 shows `rows_inserted 0`, `rows_updated 0`, `rows_unchanged 1497`, `rows_rejected 3`. That's **idempotency**: a re-run changes nothing, so CDC records nothing.

> Prefer the portal? **sqldb-cards → Query editor (preview)** works too: sign in with **SQL server authentication**, user `fintrustsqladmin`, and the password from Key Vault secret `sql-admin-password` (🔒). It asks to add your IP to the firewall: allow it.

---

## Step 5: Simulate card activity

The card application would change data all day. `04_card_activity.sql` does a few changes by hand: **2 new transactions**, **1 reversal** (`T002/CT0000856` → `REVERSED`) and **1 deletion** (`T001/CT0000649`).

```bash
bash scripts/azure/sql_run.sh sql/azure_sql/04_card_activity.sql
sleep 30
```

![Card activity](images/module-05/04-card-activity.png)

✅ **Check:** three rows come back (two `APPROVED`, one `REVERSED`). `CT0000649` doesn't appear: it was deleted.

Why `sleep 30`? The CDC **capture job** reads the transaction log about every 20 seconds.

---

## Step 6: Read what CDC captured

```bash
bash scripts/azure/sql_run.sh sql/azure_sql/05_read_changes.sql
```

![Read the changes](images/module-05/05-read-changes.png)

✅ **Check:**

1. **All changes (🔴 1): 5 rows.** 2 `insert`, `update (before)` with `APPROVED`, `update (after)` with `REVERSED`, and the `delete` with the deleted row's values. Rows of the same transaction share a `start_lsn`.
2. **Net changes (🔴 2): 4 rows.** One per key: the update's before and after collapse into one `update`.
3. **Watermark (🔴 3):** the highest LSN and its commit time. A pipeline saves this LSN and next time reads only what comes after it (Module 8).

⚠️ **If it fails:** empty results → wait another 30 seconds and run it again. `Invalid object name 'cdc.fn_cdc_get_all_changes_...'` → CDC isn't on: run Step 3 again.

Bonus: look at the raw change table: `SELECT * FROM cdc.cards_card_transaction_CT;` in `sql_run.sh`. The `__$operation` column holds 1–4.

---

## Step 7: Explore the payment events in Cosmos DB

In the portal: **cosmos-fintrust-dev-kn → Data Explorer → payments → payment_events → Items**.

![Cosmos DB Data Explorer](images/module-05/06-cosmos-data-explorer.png)

1. Click a few documents. Every one has `id`, `tenantId`, and the system properties `_rid`, `_etag`, `_ts`.
2. Find the unusual ones with **Edit Filter**, one at a time:

   ```sql
   WHERE c.schemaVersion = 2
   WHERE NOT IS_DEFINED(c.mode)
   WHERE c.id = "P000056"
   ```

   ✅ **Check:** one v2 event with `channelDevice`; one event with no `mode`; only **one** `P000056`. Cosmos DB stored the odd events as they are: the Silver layer judges them (Module 10).

3. **New SQL Query** (the icon at the top), run this, then open **Query Stats**:

   ```sql
   SELECT c.id, c.amount.value, c.mode FROM c WHERE c.tenantId = "T001" AND c.status = "SUCCESS"
   ```

![Query Stats](images/module-05/07-cosmos-query-stats.png)

✅ **Check:** 180 documents and a **Request Charge**. Now remove `c.tenantId = "T001" AND` and run it again: more documents, and a higher charge, because the query now has to visit every partition.

---

## Step 8: Run the verification

```bash
bash scripts/azure/09_verify_sql_cosmos.sh
```

![Verify](images/module-05/08-verify.png)

✅ **Check:** `Result: 20 passed, 0 failed`.

⚠️ **If it fails:**

| FAIL line | What to do |
|---|---|
| `can't run 06_verify.sql` | New Cloud Shell session: run `08_load_sql_cosmos.sh` again (safe), or wait for the paused database to wake |
| `card transactions now ... found 1499` | Step 5 didn't delete `CT0000649`: run `04_card_activity.sql` again |
| `CDC captured the activity ... found 0` | Wait 30 seconds and run the verification again |
| `payment events stored ... found nothing` | The data role isn't active yet: wait 5 minutes |

---

## Step 9 (optional): Connect DBeaver to Azure SQL

You can browse the card database from your laptop, like the PostgreSQL one in Module 4.

1. Portal → server **sql-fintrust-dev-kn** → **Networking** → **+ Add your client IPv4 address** → **Save**. (Only your IP, never a wide range.)
2. DBeaver → **New Database Connection → Azure SQL Server** (or **SQL Server**):

   | Field | Value |
   |---|---|
   | Host | `sql-fintrust-dev-kn.database.windows.net` |
   | Port | `1433` |
   | Database | `sqldb-cards` |
   | Authentication | SQL Server Authentication |
   | User | `fintrustsqladmin` |
   | Password | Key Vault secret `sql-admin-password` (🔒 leave **Save password** unticked) |

3. In the driver properties, keep `encrypt=true`. **Test Connection** (the first one may wait while the database wakes up).

✅ **Check:** you can open `cards.card_transaction` and run the queries from Step 4.

When you're done, delete your laptop's firewall rule, or leave it and remove it at the end of the project.

---

## Step 10: Verify the AI, then report back

1. Do **section 10** of the [theory page](05-azure-sql-cdc-cosmos-db.md#10-verify-the-ai): list the problems **before** opening the answer.
2. Add an entry to `ai-log.md`, then:

   ```bash
   git add ai-log.md
   git commit -m "Module 5: AI log entry"
   git push
   ```

3. Reply with your answers to **questions 2–10** from [section 11](05-azure-sql-cdc-cosmos-db.md#11-practice-assignment), including the `Result:` line of `09_verify_sql_cosmos.sh` and the net-changes output, then **"Module 5 done"**.

---

## Cost and clean-up

Nothing to pay: the SQL database uses the **free offer** and pauses (never bills) if the monthly allowance runs out; Cosmos DB uses the **free tier** at 400 of the free 1000 RU/s.

**Keep both services.** Module 8 reads the CDC changes, and Module 12 reacts to new payment events with Azure Functions. Don't raise the Cosmos DB throughput above 1000 RU/s, and don't change the database's "when the free limit is reached" setting to "continue": both would start billing.
