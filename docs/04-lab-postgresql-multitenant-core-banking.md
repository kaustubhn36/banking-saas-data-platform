# Module 4 Lab: PostgreSQL Multi-Tenant Core-Banking Database, Step by Step

> **Who is this for?** Complete beginners. Follow the steps in order, one at a time.
> **Time:** about 1–1.5 hours · **Cost:** free. The database runs on **your own computer**.
> **Theory first?** Multi-tenant keys, lookup tables, the load design and row-level security are explained in [Module 4](04-postgresql-multitenant-core-banking.md). This page is only the hands-on part.
> **Before you start:** Modules 2 and 3 are done, and the project is cloned on your laptop (Module 2, Step 9).

## Why on your laptop? (Azure Free Trial edition)

This project is built to work on an **Azure Free Trial** subscription. Free Trial subscriptions usually **can't create Azure Database for PostgreSQL** (`SkuNotAvailable` in every region), and quota increases aren't available without upgrading.

That turns out to be realistic: the bank's core-banking system runs **on-premises**, in the bank's own data centre, and the cloud data platform has to reach it. Your laptop plays that data centre. In Module 7, **Azure Data Factory** will read this database through a **self-hosted integration runtime**, exactly how companies connect on-premises databases to Azure.

Everything you learn here (tenant-first keys, constraints, rejects, upserts, row-level security, indexes) is the same SQL on any PostgreSQL. If your subscription does allow Azure PostgreSQL (Pay-As-You-Go), the [appendix](#appendix-the-same-database-on-azure-optional) shows that route.

## How to read the pictures

The pictures are **simplified illustrations**, not real screenshots, so your screen may look a little different. The **commands and outputs are the same**.

| Symbol | Meaning |
|---|---|
| 🔴 **1**, **2**, **3** | Red numbered circles: look at or do that, in that order |
| ✅ **Check** | What you should see when the step worked |
| ⚠️ **If it fails** | The most common problem and the fix |
| 🔒 **Secret** | Never screenshot, paste into chat, or commit this value |

---

## Progress checklist

- [ ] Step 1: Check PostgreSQL on your laptop
- [ ] Step 2: Get the latest project
- [ ] Step 3: Build and load the database (one command)
- [ ] Step 4: Connect with psql and look around
- [ ] Step 5: Read the load results and the rejects
- [ ] Step 6: Test row-level security
- [ ] Step 7: Run the verification again on your own
- [ ] Step 8 (optional): Browse it in VS Code or DBeaver
- [ ] Step 9: Verify the AI, then report back

---

## Step 1: Check PostgreSQL on your laptop

Open **PowerShell** (Windows) or **Terminal** (macOS/Linux) and run:

```powershell
psql --version
```

✅ **Check:** something like `psql (PostgreSQL) 17.2`. Any version **14 or newer** is fine.

⚠️ **If it fails:**

| Message | What to do |
|---|---|
| `psql is not recognized` (Windows) but PostgreSQL is installed | Add its `bin` folder for this window: `$env:Path += ";C:\Program Files\PostgreSQL\17\bin"` (change `17` to your version). To make it permanent: Windows search → *Edit the system environment variables* → Environment Variables → Path → New |
| PostgreSQL isn't installed | Install it from **postgresql.org/download** (Windows: the EDB installer, keep the defaults, **remember the password you set for `postgres`**, port 5432). macOS: `brew install postgresql@17` |
| `connection refused` later | The PostgreSQL service isn't running. Windows: *Services* → `postgresql-x64-17` → Start. macOS: `brew services start postgresql@17` |

---

## Step 2: Get the latest project

In your project folder (the one you cloned in Module 2):

```powershell
cd C:\path\to\banking-saas-data-platform     # your folder
git pull
dir sql\postgres                             # ls sql/postgres on macOS/Linux
```

✅ **Check:** you see `01_…` to `07_verify.sql` and `run_all.psql`.

---

## Step 3: Build and load the database (one command)

Read the script first (open `scripts\local\setup_postgres.ps1` in VS Code). It:

1. asks for your PostgreSQL password **once** (🔒 not shown, not saved, cleared at the end);
2. creates the `corebanking` database if it doesn't exist;
3. runs `sql/postgres/run_all.psql`: schemas `01`–`05`, then copies the five CSV files into staging and calls `staging.load_all()`;
4. runs `sql/postgres/07_verify.sql`: 17 PASS/FAIL checks.

**Windows (PowerShell):**

```powershell
powershell -ExecutionPolicy Bypass -File scripts\local\setup_postgres.ps1
```

**macOS / Linux / Git Bash:**

```bash
bash scripts/local/setup_postgres.sh
```

It uses user `postgres` on `localhost:5432`. Different settings? Set them first, e.g. `$env:PGUSER="myuser"; $env:PGPORT="5433"` (PowerShell) or `PGUSER=myuser bash scripts/local/setup_postgres.sh`.

![Run the setup script](images/module-04/11-local-setup.png)

✅ **Check:** the load summary (🔴 2):

| table_name | rows_read | rows_inserted | rows_updated | rows_skipped | rows_rejected |
|---|---|---|---|---|---|
| platform.tenant | 3 | 3 | 0 | 0 | 0 |
| core.branch | 19 | 18 | 0 | 1 | 0 |
| core.customer | 603 | 596 | 1 | 1 | 5 |
| core.account | 901 | 890 | 0 | 1 | 10 |
| core.loan | 150 | 146 | 0 | 0 | 4 |

and at the end **`passed 17 | failed 0`** (🔴 3).

Run the script a **second time**. Now `rows_inserted` is 0 and almost everything is `rows_skipped`: the load is **idempotent**. Re-running it never duplicates data (theory section 4.5).

⚠️ **If it fails:**

| Message | What to do |
|---|---|
| `password authentication failed` | Wrong password for that user. It's the one you chose when you installed PostgreSQL |
| `permission denied to create database` / `to create role` | Your user isn't allowed to. Use `postgres`, or give your user the rights once as `postgres`: `ALTER ROLE myuser CREATEDB CREATEROLE;` |
| `could not open file "datasets/…"` | Run it from the project folder, or with the full path as shown above. The script moves to the project root itself, so check that `datasets\postgres\*.csv` exist (`git pull`) |
| `running scripts is disabled on this system` | You ran `.\setup_postgres.ps1` directly. Use the `powershell -ExecutionPolicy Bypass -File …` line above (it allows only this one run) |
| Odd characters / `invalid byte sequence` | The script sets `PGCLIENTENCODING=UTF8`. If you run `psql` by hand on Windows, run `$env:PGCLIENTENCODING="UTF8"` first |

---

## Step 4: Connect with psql and look around

```powershell
psql -U postgres -d corebanking
```

Type the password when asked (🔒 it isn't shown as you type).

![psql connect](images/module-04/12-local-psql.png)

✅ **Check:** the prompt becomes `corebanking=#` (🔴 1). Try:

```sql
\dn                          -- schemas: core, platform, ref, staging, util
\dt core.*                   -- the four core tables
\d core.account              -- columns, keys, CHECKs, foreign keys, indexes, triggers, policies
SELECT * FROM ref.account_type;
```

Look at `\d core.account` carefully (🔴 2): the primary key `(tenant_id, account_id)`, foreign keys that include `tenant_id`, the named CHECK constraints and the RLS policy. That's section 4.3 of the theory.

> The prompt ends in `#` because `postgres` is a **superuser**. Superusers bypass row-level security, which is why Step 6 switches to the application role first. In a company, nobody connects as a superuser for daily work.

---

## Step 5: Read the load results and the rejects

Still in `psql`, run the first sections of `sql/postgres/06_explore_and_test.sql`. Open it in VS Code and copy one section at a time, or run all of it with `\i sql/postgres/06_explore_and_test.sql` (start `psql` from the project folder) and scroll.

```sql
SELECT * FROM staging.load_summary;

SELECT table_name, tenant_id, business_key, constraint_name, left(reason, 90) AS reason
FROM staging.load_reject
WHERE batch_id = (SELECT max(batch_id) FROM staging.load_batch)
ORDER BY table_name, tenant_id, business_key;
```

![Rejects](images/module-04/06-rejects.png)

✅ **Check:** **19** rejected rows. For each one, the reason is the database's own message (🔴 1), usually naming the constraint (🔴 2). Look for:

- `C00070` with an **empty tenant** (the "NoTenant" row): a NOT NULL violation.
- `C00050` with home branch `BR999`: `fk_customer_home_branch`.
- `A000048` in **USD**: the currency isn't in `ref.currency`.
- `A000020` and `A000232`: their customer `C00020` was rejected, so they're orphans (🔴 3).

Then sections 3 and 4: rows per tenant, and the newer version of `T002 / C00065` (phone `+91-9000000001`).

---

## Step 6: Test row-level security

Run sections 5–7 of `06_explore_and_test.sql`:

```sql
-- the cross-tenant join bug, measured
SELECT 'wrong join (customer_id only)' AS query, count(*) FROM core.account a JOIN core.customer c ON c.customer_id = a.customer_id
UNION ALL
SELECT 'right join (tenant_id + customer_id)', count(*) FROM core.account a JOIN core.customer c ON c.tenant_id = a.tenant_id AND c.customer_id = a.customer_id;

SET ROLE app_tenant_user;
SELECT count(*) FROM core.customer;                                   -- no tenant set
SET app.tenant_id = 'T002';
SELECT tenant_id, count(*) FROM core.customer GROUP BY tenant_id;     -- only T002
SELECT count(*) FROM core.customer WHERE tenant_id = 'T001';          -- asking for Northwind
SELECT count(*) FROM core.account a JOIN core.customer c ON c.customer_id = a.customer_id;  -- the bug, under RLS
RESET app.tenant_id;
RESET ROLE;
```

![RLS demo](images/module-04/07-rls-demo.png)

✅ **Check:**

| Query | Result | Meaning |
|---|---|---|
| Wrong join / right join | **2,657** / **890** (🔴 1) | Forgetting `tenant_id` nearly triples the rows |
| No tenant set | **0** (🔴 2) | Fail closed |
| As T002 | only **T002**, 198 customers (🔴 3) | Isolation |
| T002 asking for T001 | **0** | Even an explicit filter can't cross tenants |
| The buggy join under RLS | **296** (T002's accounts) | RLS makes the bug harmless |

⚠️ If you see all tenants, you forgot `SET ROLE app_tenant_user`. Your login is a superuser (or owns the tables), and both bypass RLS.

Finish with sections 8–9 (the `updated_at` trigger test, rolled back, and the `EXPLAIN` plans), then type `\q` to leave psql.

---

## Step 7: Run the verification again on your own

The setup script already ran it once. Run it by hand so you know the command:

```powershell
psql -U postgres -d corebanking -f sql/postgres/07_verify.sql
```

![Verify output](images/module-04/13-local-verify.png)

✅ **Check:** 17 `PASS` lines (🔴 1) and **`passed 17 | failed 0`** (🔴 2). The checks cover schemas, lookup tables, row counts, the 19 rejects, the newer-version rule, RLS (enabled, policies, fail-closed, isolation) and the `updated_at` indexes. The RLS checks run inside a transaction that is rolled back, so nothing changes.

---

## Step 8 (optional): Browse it in VS Code or DBeaver

Use any PostgreSQL tool you like (VS Code's **PostgreSQL** extension, DBeaver, pgAdmin):

| Field | Value |
|---|---|
| Host | `localhost` |
| Port | `5432` |
| Database | `corebanking` |
| User | `postgres` |
| Password | yours (leave **Save password** unticked on shared computers) |
| SSL | off is fine for `localhost` |

✅ **Check:** you can browse the `core` schema and run the queries from Step 5.

---

## Step 9: Verify the AI, then report back

1. Do **section 10** of the [theory page](04-postgresql-multitenant-core-banking.md#10-verify-the-ai): list the problems **before** opening the answer.
2. Add an entry to `ai-log.md`, then:

   ```powershell
   git add ai-log.md
   git commit -m "Module 4: AI log entry"
   git push
   ```

3. Reply with your answers to **questions 2–9** from [section 11](04-postgresql-multitenant-core-banking.md#11-practice-assignment), including the `passed | failed` line of `07_verify.sql` and the `load_summary` output, then **"Module 4 done"**.

---

## Cost and clean-up

Nothing to pay. **Keep the `corebanking` database**: Module 7 extracts from it with Azure Data Factory. To start completely fresh: `psql -U postgres -c "DROP DATABASE corebanking"`, then run Step 3 again.

---

## Appendix: the same database on Azure (optional)

Only if your subscription **can** create Azure Database for PostgreSQL (for example Pay-As-You-Go). On a Free Trial, the create step fails with `SkuNotAvailable`. That's the reason for the laptop route above, not a mistake on your side.

In **Cloud Shell**, from the project folder:

```bash
bash scripts/azure/05_postgres.sh          # create the server (5–10 min), firewall, database, load
bash scripts/azure/06_verify_postgres.sh   # server settings + the same database checks
bash scripts/azure/pg_power.sh stop        # ALWAYS stop it after a session: it costs money while running
```

![Run the PostgreSQL script](images/module-04/01-run-postgres-script.png)

It creates `psql-fintrust-dev-kn` (PostgreSQL 17, Burstable B1ms, 32 GiB, 7-day backups, public access with a firewall rule for your Cloud Shell IP only), with the admin password read from Key Vault. The SQL it runs is the same `01`–`05` files and CSV load as Step 3.

| Message | What to do |
|---|---|
| `(SkuNotAvailable) Specified SKU is not supported in this region` | Capacity isn't offered to your subscription there. On a Free Trial this is expected: use the laptop route. On Pay-As-You-Go, wait for the failed server to finish `Dropping` (the script waits), then try `PG_SKU=Standard_B2s` or another region with `PG_LOCATION=northeurope` |
| `The location is restricted from performing this operation` | Your subscription is blocked from that region. Check with `az postgres flexible-server list-skus --location <region> --query "[0].reason" -o tsv`: empty means allowed |
| `Firewall rule operations are not supported for a server without public access enabled` | Created by an older version of the script. `git pull` and run it again: it switches public access on, still with no open rules |

![Stop the server](images/module-04/10-stop-server.png)

⚠️ Azure **automatically restarts** a stopped server after **7 days**. Check `bash scripts/azure/pg_power.sh status` weekly, and watch your budget alerts.
