# Module 4: PostgreSQL Multi-Tenant Core-Banking Database

> **Goal:** build the core-banking **source system** the data platform will extract from: a **PostgreSQL** database with a multi-tenant schema (tenant-first keys, tenant-aware foreign keys, lookup tables), a **constraint-driven load** that records every rejected row and why, **row-level security** so one bank can never see another's data, and the `updated_at` discipline that incremental loads depend on.
> **Time:** theory 1.5–2 hours · lab 1–1.5 hours · **Cost:** free. It runs on the PostgreSQL on your laptop (see the Free Trial note below)
> **Hands-on part:** [Module 4 Lab](04-lab-postgresql-multitenant-core-banking.md) (step by step, with pictures)
> **Before you start:** Modules 2 and 3 are done, and PostgreSQL 14+ is installed on your laptop.

> **Azure Free Trial edition.** Free Trial subscriptions usually can't create Azure Database for PostgreSQL (`SkuNotAvailable` in every region), and quota increases need an upgrade. So the core-banking database runs on **your laptop**, playing the bank's **on-premises** system. That's realistic: in Module 7, Azure Data Factory reaches it through a **self-hosted integration runtime**, the standard way companies connect on-premises databases to Azure. All the SQL in this module is identical on Azure; section 4.1 and the lab's appendix describe the Azure server for subscriptions that allow it.

---

## 1. What is it?

Every bank on FinTrust's platform keeps its **branches, customers, accounts and loans** in one PostgreSQL database, the core-banking system. The banking application reads and writes it all day; the data platform **extracts** from it into the lake (Modules 7–8).

| What we build | Name / detail |
|---|---|
| Server | The PostgreSQL 14+ on your laptop (`localhost:5432`). On Pay-As-You-Go: Azure `psql-fintrust-dev-kn`, PostgreSQL 17, Burstable B1ms |
| Database | `corebanking` |
| Schemas | `platform` (tenant register), `ref` (lookup tables), `core` (banking tables), `staging` (raw files + load log), `util` (helpers) |
| Tables | 9 lookup tables, `platform.tenant`, `core.branch`, `core.customer`, `core.account`, `core.loan` |
| Load | CSV → `staging.*_raw` (text) → `CALL staging.load_all()` → `core.*`, with rejects in `staging.load_reject` |
| Security | Roles `app_tenant_user` (one tenant, enforced by RLS) and `etl_reader` (all tenants, read-only) |

### Words you'll hear in this module

| Term | Plain-English meaning |
|---|---|
| **Flexible server** | Azure's managed PostgreSQL: Azure runs the machine, patches, backups; you get a normal PostgreSQL |
| **Burstable (B-series)** | Cheapest compute: low baseline CPU that can burst. Good for dev, not production |
| **Source system** | The operational database where data is created. The lake copies from it, never the other way |
| **Composite key** | A primary key made of several columns, here `(tenant_id, customer_id)` |
| **Lookup (reference) table** | A small table that lists the allowed codes, e.g. account types |
| **Staging table** | A landing table that accepts the file exactly as it is, all text |
| **Upsert** | Insert, or update if the key already exists (`INSERT ... ON CONFLICT DO UPDATE`) |
| **Row-level security (RLS)** | PostgreSQL filters rows per user/session using **policies** |
| **Watermark** | The latest `updated_at` already copied; the next extraction takes only newer rows |
| **Idempotent** | Running it twice gives the same result as running it once |

---

## 2. Why do we need it? The business problem

The lake is only as good as its sources. For a multi-tenant banking SaaS the source database must guarantee three things the platform relies on later:

1. **Integrity at the source.** An account must belong to a real customer **of the same bank**; a balance can't be negative; an account type must be one the platform knows. Catching this in the database is far cheaper than cleaning it in every report.
2. **Tenant isolation.** A bug in the banking app must not show Contoso's customers to Northwind's staff. Relying on every developer to remember `WHERE tenant_id = ...` is how leaks happen.
3. **Change tracking.** The data platform copies only what changed since last time (Module 8). That works only if `updated_at` changes **every** time a row changes.

A data engineer who understands source-system design asks the right questions when a pipeline breaks, and can design sources that are easy to extract from. That's also why interviewers for this kind of role ask about multi-tenant schema design and RLS.

---

## 3. Real-world example

**Monday:** Contoso Bank migrates its branch data to FinTrust. The migration file has a customer whose home branch, `BR999`, doesn't exist.

- **Without constraints:** the customer is inserted. Reports join customers to branches and silently drop them. Three weeks later the regulator's customer count doesn't match.
- **With this module's design:** the row fails `fk_customer_home_branch`, lands in `staging.load_reject` with the database's own error message, and the migration report says *"1 customer rejected: unknown home branch BR999"*. The bank fixes it the same day.

**Wednesday:** a developer writes a new screen, *"customers with dormant accounts"*, and forgets the tenant filter in one join.

- **Without RLS:** Northwind's staff see Contoso's customers. That's a reportable data breach.
- **With RLS:** the session says `SET LOCAL app.tenant_id = 'T001'`; PostgreSQL adds the tenant filter to **every** table in the query. The bug returns correct, Northwind-only results.

---

## 4. Concepts in depth

### 4.1 Where the database runs: on-premises vs Azure Database for PostgreSQL

In this edition the database runs on your laptop, like a bank's on-premises server. If you later move it to Azure, these are the choices you'd make (the lab's appendix has a script for it):

| Setting | Options | Our choice | Why |
|---|---|---|---|
| Compute tier | Burstable · General Purpose · Memory Optimized | **Burstable B1ms** | Cheapest. Production banking would be General Purpose or higher |
| Storage | 32 GB and up (can grow, can't shrink) | 32 GB | Our data is tiny |
| PostgreSQL version | Supported major versions (e.g. 16, 17, newer) | **17** | Recent and widely supported. If your region doesn't offer it, set `PG_VERSION` in `config.sh` |
| High availability | Off · same-zone · zone-redundant standby | Off | Doubles the cost; production would use zone-redundant |
| Backups | 7–35 days, point-in-time restore | 7 days | Restore to any second in the last week |
| Network | Public endpoint + firewall rules · private VNet | Public + firewall | Simple for learning. Production uses private networking (Module 13) |
| Authentication | PostgreSQL passwords · Microsoft Entra ID | Password from Key Vault | Entra/managed identity access comes with the pipelines (Module 7) |
| Power | Running · **Stopped** | Stop after each session | A stopped server costs only storage. Azure auto-starts it after 7 days |

Connections are **TLS-encrypted** (`sslmode=require`). The firewall blocks everything by default; our script adds one rule for your current Cloud Shell IP.

### 4.2 Multi-tenancy inside a database

| Model | How | Good | Watch out |
|---|---|---|---|
| **Shared tables, `tenant_id` column** (we use this) | All banks in the same tables | One schema to maintain; cheap; easy cross-tenant analytics for the platform | Every key, join and query must respect the tenant: enforce with keys + RLS |
| Schema per tenant | `t001.customer`, `t002.customer` | Clear separation, per-tenant backup/restore is easier | Hundreds of schemas to migrate on each release |
| Database per tenant | `corebanking_t001`... | Strongest isolation, per-tenant performance and deletion | Most expensive; cross-tenant reporting needs a separate pipeline |

Many SaaS companies start with shared tables and move very large or regulated customers to their own database later. The data platform must handle both: another reason every lake row carries `tenant_id`.

### 4.3 Keys: tenant first, everywhere

```sql
CONSTRAINT pk_customer PRIMARY KEY (tenant_id, customer_id)

CONSTRAINT fk_account_customer FOREIGN KEY (tenant_id, customer_id)
  REFERENCES core.customer (tenant_id, customer_id)
```

- **Composite primary key:** `C00001` exists once per bank, so `customer_id` alone isn't unique.
- **Tenant-aware foreign key:** because the foreign key includes `tenant_id`, an account of Northwind (T001) **cannot** reference a Contoso (T002) customer, even through a bug. A foreign key on `customer_id` alone would allow exactly that.
- **`tenant_id` first** in the key means its index serves both `WHERE tenant_id = ?` and `WHERE tenant_id = ? AND customer_id = ?`: the two most common lookups in a multi-tenant app.

```mermaid
erDiagram
    TENANT ||--o{ BRANCH : "tenant_id"
    TENANT ||--o{ CUSTOMER : "tenant_id"
    BRANCH ||--o{ CUSTOMER : "tenant_id + home_branch_id"
    CUSTOMER ||--o{ ACCOUNT : "tenant_id + customer_id"
    BRANCH ||--o{ ACCOUNT : "tenant_id + branch_id"
    CUSTOMER ||--o{ LOAN : "tenant_id + customer_id"
    BRANCH ||--o{ LOAN : "tenant_id + branch_id"
```

### 4.4 Allowed codes live in lookup tables, not in code

| Approach | Example | Problem |
|---|---|---|
| `CHECK (status IN ('ACTIVE','DORMANT','CLOSED'))` | Codes inside the constraint | A new status needs a schema change and a deployment |
| PostgreSQL `ENUM` type | `CREATE TYPE account_status AS ENUM (...)` | Values can't be removed easily; no description; awkward across systems |
| A list inside the load function | `IF status NOT IN (...)` | Rules duplicated in code; drifts from the database |
| **Lookup table + foreign key** (we use this) | `REFERENCES ref.account_status` | A new code is an `INSERT`. Descriptions live with the code. The lake can copy `ref.*` too |

The same idea applies to the load: `staging.load_all()` contains **no list of valid values and no thresholds**. It pushes every row through the real constraints and records what the database says.

### 4.5 Loading: staging, constraints, rejects, upserts

```mermaid
flowchart LR
    CSV["CSV files"] -- "\copy (all text)" --> RAW["staging.*_raw"]
    RAW -- "CALL staging.load_all()" --> TRY{"INSERT ... ON CONFLICT<br/>through core constraints"}
    TRY -- "ok, new key" --> INS["core.* inserted"]
    TRY -- "ok, newer updated_at" --> UPD["core.* updated"]
    TRY -- "same or older version" --> SKIP["skipped"]
    TRY -- "constraint or type error" --> REJ["staging.load_reject<br/>+ reason + raw row (jsonb)"]
```

| Design choice | Why |
|---|---|
| **Staging is all text** | `\copy` never fails on bad data, so nothing is lost before you can inspect it |
| **Normalise codes** (`util.clean_code`: trim + upper case) | `'savings '` and `'verified'` are clearly SAVINGS and VERIFIED: fix formatting, never meaning |
| **Free text stays as sent** | Names like `'  rahul '` are stored as received; Silver standardises them (Module 10) |
| **Strict dates** (`util.parse_iso_date`) | `15/08/1985` could be read two ways. Guessing is worse than rejecting |
| **Row by row, each in its own sub-transaction** | One bad row doesn't stop the batch; its error is captured with `GET STACKED DIAGNOSTICS` |
| **Oldest `updated_at` first + `WHERE target.updated_at < excluded.updated_at`** | When a key appears twice, the newer version wins; an identical copy is skipped; re-running changes nothing (idempotent) |
| **Children of rejected parents are rejected too** | If customer C00020 is rejected, its accounts fail `fk_account_customer`. That's correct: they'd be orphans |

> Row-by-row loading is fine for thousands of rows. For millions you'd load set-based (validate with joins, insert valid rows in one statement, write rejects in another), or use `COPY` into a staging table plus `MERGE`. The **design** (staging → constraints → rejects with reasons → idempotent upsert) stays the same.

### 4.6 Row-level security (RLS)

```sql
ALTER TABLE core.customer ENABLE ROW LEVEL SECURITY;

CREATE POLICY tenant_isolation ON core.customer
  FOR ALL TO app_tenant_user
  USING      (tenant_id = platform.current_tenant_id())   -- which rows can be read/changed
  WITH CHECK (tenant_id = platform.current_tenant_id());  -- which rows can be written

CREATE POLICY etl_read_all ON core.customer
  FOR SELECT TO etl_reader
  USING (true);                                           -- the data platform reads every tenant
```

The application, at the start of each transaction:

```sql
BEGIN;
SET LOCAL app.tenant_id = 'T001';   -- LOCAL: resets at COMMIT, safe with connection pools
SELECT ... ;                        -- PostgreSQL adds "AND tenant_id = 'T001'" to every RLS table
COMMIT;
```

| Rule | Detail |
|---|---|
| **Fail closed** | `current_setting('app.tenant_id', true)` returns NULL if not set, `tenant_id = NULL` is never true, so **zero rows**. Forgetting to set the tenant shows nothing rather than everything |
| **`SET LOCAL`, not `SET`** | With a connection pool, a plain `SET` would leak the tenant to the next request that reuses the connection |
| **Owners bypass RLS** | The table owner (our admin) sees everything unless the table uses `FORCE ROW LEVEL SECURITY`. Applications must **never** connect as the owner |
| **Superusers and `BYPASSRLS` roles** bypass it too | Another reason for least-privilege roles |
| **Policies are OR-ed** | `app_tenant_user` and `etl_reader` each get their own policy; a role sees the union of the policies that apply to it |
| **Performance** | The policy is just a predicate; with `tenant_id` leading every index it costs almost nothing |

### 4.7 `updated_at`: the column incremental loads depend on

```sql
CREATE TRIGGER trg_touch_updated_at BEFORE UPDATE ON core.account
FOR EACH ROW EXECUTE FUNCTION util.touch_updated_at();
-- If an UPDATE doesn't set updated_at, the trigger sets it to now().
```

Module 8's incremental query is `WHERE updated_at > :last_watermark`. It silently misses changes if any code path updates a row without moving `updated_at`; the trigger closes that gap. Two limits remain, and you'll meet both later:

- **Hard deletes** leave no row to find. Options: soft delete (`is_deleted` + `updated_at`), or **CDC** (Module 5 does this on Azure SQL).
- **Long transactions** can commit a row with an `updated_at` **older** than a watermark already taken. Extractions use a small overlap window, and Silver de-duplicates.

### 4.8 Indexes for a multi-tenant source

| Index | Serves |
|---|---|
| Primary keys `(tenant_id, id)` | Single-row lookups, tenant scans |
| `(tenant_id, customer_id)` on `account` and `loan`, `(tenant_id, branch_id)`... | Foreign-key checks and joins (**PostgreSQL does not index the referencing side automatically**) |
| `(updated_at)` on each core table | Incremental extraction across all tenants |

Read plans with `EXPLAIN`. On ~600 rows the planner correctly prefers a **sequential scan** (reading 10 pages is cheaper than using an index); the lab shows how to see the index plan the query gets at production size.

### 4.9 Roles and least privilege

| Role | Login? | Can do | Used by |
|---|---|---|---|
| `fintrustadmin` | Yes | Owns the schema, runs migrations and loads | You, scripts |
| `app_tenant_user` | Group role | `SELECT` on `ref`, `core`, `platform.tenant`; RLS limits it to one tenant | The banking application's logins |
| `etl_reader` | Group role | `SELECT` everything, all tenants | The data platform's extraction login (Module 7) |

Applications get **their own login, granted a group role**, never the admin. The admin password lives only in Key Vault.

### 4.10 Cost: stop the server (Azure route only)

On your laptop this costs nothing. If you use the Azure server instead:

| State | You pay for |
|---|---|
| **Running** | Compute (per hour) + storage + backups |
| **Stopped** | Storage + backups only |

```bash
bash scripts/azure/pg_power.sh stop     # at the end of every study session
bash scripts/azure/pg_power.sh start    # when you need it again (1–3 minutes)
```

Azure **restarts a stopped server automatically after 7 days**, so check `pg_power.sh status` regularly. Look up current prices for B1ms in your region in the Azure pricing calculator; left running all month, it would use a large part of a small learning budget. (Some Azure free-account offers include B1ms hours: check your subscription's benefits.)

---

## 5. Portal steps (summary)

The [lab](04-lab-postgresql-multitenant-core-banking.md) walks through each one with pictures:

1. Check that PostgreSQL 14+ and `psql` work on your laptop.
2. `git pull`, then run `scripts/local/setup_postgres.ps1` (Windows) or `.sh`: it creates `corebanking`, applies 01–05, loads the CSVs and runs the 17 checks.
3. Connect with `psql`, run `sql/postgres/06_explore_and_test.sql` section by section.
4. Run `sql/postgres/07_verify.sql` yourself.
5. Optional: browse it in VS Code or DBeaver.
6. Optional (Pay-As-You-Go only): the same database on Azure, from the lab's appendix.

---

## 6. Practical implementation

| File | What it does |
|---|---|
| [`sql/postgres/01_schemas_and_roles.sql`](../sql/postgres/01_schemas_and_roles.sql) | Schemas, group roles, helper functions (`parse_iso_date`, `clean_code`, `touch_updated_at`) |
| [`sql/postgres/02_reference_tables.sql`](../sql/postgres/02_reference_tables.sql) | 9 lookup tables with their codes, and `platform.tenant` |
| [`sql/postgres/03_core_tables.sql`](../sql/postgres/03_core_tables.sql) | Branch, customer, account, loan: composite keys, tenant-aware FKs, named CHECKs, triggers, indexes |
| [`sql/postgres/04_staging_and_load.sql`](../sql/postgres/04_staging_and_load.sql) | Raw tables, load log, `staging.load_table`, `CALL staging.load_all()`, `staging.load_summary` |
| [`sql/postgres/05_row_level_security.sql`](../sql/postgres/05_row_level_security.sql) | Grants, `platform.current_tenant_id()`, two policies per table |
| [`sql/postgres/06_explore_and_test.sql`](../sql/postgres/06_explore_and_test.sql) | Guided queries: load results, rejects, RLS demo, the cross-tenant join bug, `EXPLAIN` |
| [`sql/postgres/07_verify.sql`](../sql/postgres/07_verify.sql) | 17 read-only PASS/FAIL checks, including RLS (rolled back) |
| [`sql/postgres/run_all.psql`](../sql/postgres/run_all.psql) | One `psql` run: applies 01–05, copies the CSVs into staging, calls the load, prints the summary |
| [`scripts/local/setup_postgres.ps1`](../scripts/local/setup_postgres.ps1) / [`.sh`](../scripts/local/setup_postgres.sh) | Laptop route: asks the password once, creates `corebanking`, runs `run_all.psql` and `07_verify.sql` |
| [`scripts/azure/05_postgres.sh`](../scripts/azure/05_postgres.sh) | Azure route (Pay-As-You-Go): server, firewall rule, database, same load |
| [`scripts/azure/06_verify_postgres.sh`](../scripts/azure/06_verify_postgres.sh) | Azure route: server settings + database checks |
| [`scripts/azure/pg_power.sh`](../scripts/azure/pg_power.sh) | Azure route: `status` / `start` / `stop` |

Every SQL file is **safe to re-run** (`IF NOT EXISTS`, `CREATE OR REPLACE`, `ON CONFLICT`).

---

## 7. Explanation: the important lines

**The password never appears.**

```bash
PG_ADMIN_PASSWORD=$(az keyvault secret show --vault-name "$KV" --name pg-admin-password --query value -o tsv)
export PGPASSWORD="$PG_ADMIN_PASSWORD" PGSSLMODE=require ...
```

It goes from Key Vault into an environment variable that `psql` reads. It's never echoed or written to a file.

**Strict, explicit parsing.**

```sql
util.parse_iso_date($1->>'date_of_birth', 'date_of_birth')   -- yyyy-MM-dd or a clear error
util.clean_code($1->>'kyc_status')                           -- '  verified ' -> 'VERIFIED'
util.parse_source_timestamp($1->>'updated_at')               -- source times are UTC, said explicitly
```

**Capturing the database's own reason.**

```sql
EXCEPTION WHEN others THEN
  GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE,
                          v_constraint = CONSTRAINT_NAME,
                          v_message = MESSAGE_TEXT;
  CALL staging.log_reject(..., v_constraint, v_message, r);   -- r = the raw row as jsonb
```

Named constraints (`ck_account_balance_not_negative`) turn into readable reasons for free.

**Newer wins, re-runs change nothing.**

```sql
ON CONFLICT (tenant_id, customer_id) DO UPDATE SET ..., updated_at = EXCLUDED.updated_at
  WHERE core.customer.updated_at < EXCLUDED.updated_at
RETURNING (xmax = 0)      -- true = inserted, false = updated, no row = skipped
```

`xmax = 0` is a PostgreSQL trick: a freshly inserted row version has no deleting transaction yet.

**RLS that fails closed.**

```sql
SELECT nullif(current_setting('app.tenant_id', true), '')   -- true = return NULL if not set
```

---

## 8. Expected output

`SELECT * FROM staging.load_summary;` after the first load:

| table_name | rows_read | rows_inserted | rows_updated | rows_skipped | rows_rejected |
|---|---|---|---|---|---|
| platform.tenant | 3 | 3 | 0 | 0 | 0 |
| core.branch | 19 | 18 | 0 | 1 | 0 |
| core.customer | 603 | 596 | 1 | 1 | 5 |
| core.account | 901 | 890 | 0 | 1 | 10 |
| core.loan | 150 | 146 | 0 | 0 | 4 |

Rows per tenant:

| Tenant | Branches | Customers | Accounts | Loans |
|---|---|---|---|---|
| T001 Northwind Bank | 6 | 199 | 296 | 48 |
| T002 Contoso Bank | 6 | 198 | 296 | 49 |
| T003 Fabrikam Bank | 6 | 199 | 298 | 49 |

- 19 rejected rows, each with a constraint or error message.
- `T002 / C00065` has phone `+91-9000000001` (the newer version won).
- Wrong join (customer_id only) returns **2,657** rows; the right join returns **890**.
- As `app_tenant_user`: **0** rows without a tenant; only T002 rows after `SET app.tenant_id = 'T002'`.
- `07_verify.sql`: **passed 17, failed 0**.
- Running the setup script again: all rows **skipped**, nothing inserted (idempotent). The same 19 rows are rejected again in the new batch, because the source files still contain them.

---

## 9. Common errors

| Error / symptom | Cause | Fix |
|---|---|---|
| `psql is not recognized` | PostgreSQL's `bin` folder isn't on PATH | `$env:Path += ";C:\Program Files\PostgreSQL\17\bin"` (your version), or add it permanently |
| `password authentication failed for user "postgres"` | Wrong local password | It's the one you chose when installing PostgreSQL |
| `permission denied to create database` / `role` | Your login lacks the rights | Use `postgres`, or as `postgres`: `ALTER ROLE <you> CREATEDB CREATEROLE;` |
| `could not open file "datasets/..."` | `psql` started outside the project folder | Use the setup script (it moves to the project root), or `cd` to the project folder first |
| `scripts/azure/...: No such file or directory` (Azure route) | New Cloud Shell session: you're in `~` | `cd ~/banking-saas-data-platform && git pull` (clone first if missing) |
| `LocationIsOfferRestricted` / "subscription is restricted from provisioning in this region" | Some subscription types can't create PostgreSQL in some regions | Run with another region for the server only: `PG_LOCATION=southindia bash scripts/azure/05_postgres.sh` (and use the same `PG_LOCATION` in later modules, or set it in `config.sh`) |
| `(SkuNotAvailable) Specified SKU is not supported in this region` (Azure route) | On a Free Trial: PostgreSQL capacity isn't offered to the subscription. On Pay-As-You-Go: no spare capacity there right now | Free Trial: use the laptop route. Pay-As-You-Go: wait for `Dropping` to finish, then `PG_SKU=Standard_B2s` or another region |
| `Firewall rule operations are not supported for a server without public access enabled` | In current Azure CLI versions `--public-access None` means Disabled | The script now creates the server with `--public-access Enabled` (no rules until it adds yours) and fixes older servers |
| "version 17 is not supported" | Version not offered in the region yet | `PG_VERSION=16 bash scripts/azure/05_postgres.sh`, or set it in `config.sh` |
| Server name already exists | Names are global | Edit the `PG_SERVER` line in `config.sh` (e.g. `psql-fintrust-dev-kn7`), commit, re-run |
| `connection to server ... timed out` / `no pg_hba.conf entry` / "not allowed to connect" | Firewall doesn't include your current IP. Cloud Shell gets a new IP each session | Re-run `05_postgres.sh` (it updates the `cloudshell` rule). For your laptop, add your IP in **Networking** |
| `password authentication failed` | Wrong user or the secret changed | User is `fintrustadmin`; the password is read from Key Vault, never typed |
| `SSL connection is required` | Client without TLS | Use `sslmode=require` |
| `permission denied to set role "app_tenant_user"` | 01 wasn't applied, so the admin isn't a member | Re-run `05_postgres.sh` (it re-applies 01–05 safely) |
| RLS test shows all tenants | You're a **superuser** (`postgres`) or the table **owner**; both bypass RLS | `SET ROLE app_tenant_user;` first, as in `06_explore_and_test.sql` |
| `unrecognized configuration parameter "app.tenant_id"` | Called `current_setting('app.tenant_id')` without the second argument `true` | Use `current_setting('app.tenant_id', true)` |
| Verify script: "server state is Stopped" | You stopped it, or it auto-stopped | `bash scripts/azure/pg_power.sh start` |
| Server running again days after you stopped it | Azure auto-starts after 7 days | Stop it again; check `pg_power.sh status` weekly |

---

## 10. Verify the AI

An engineer asked an AI assistant: *"Create PostgreSQL tables for a multi-tenant banking app with customers and accounts, and add row-level security."* It returned:

```sql
CREATE TABLE customers (
  customer_id text PRIMARY KEY,
  tenant_id   text,
  name        text,
  kyc_status  text CHECK (kyc_status IN ('VERIFIED','PENDING','REJECTED'))
);
CREATE TABLE accounts (
  account_id  text PRIMARY KEY,
  tenant_id   text,
  customer_id text REFERENCES customers(customer_id),
  balance     numeric
);
ALTER TABLE customers ENABLE ROW LEVEL SECURITY;
CREATE POLICY tenant_policy ON customers
  USING (tenant_id = current_setting('app.tenant_id'));
-- The app connects as the database owner and runs:  SET app.tenant_id = '...';
```

It runs. **Find at least seven problems** before opening the answer.

<details>
<summary>Answer (open after trying)</summary>

| # | Problem | Why it matters | Better (this module) |
|---|---|---|---|
| 1 | `customer_id` alone is the primary key | `C00001` exists in every bank: the second bank can't even insert its customers | `PRIMARY KEY (tenant_id, customer_id)` |
| 2 | `tenant_id` is nullable | A row with no tenant belongs to nobody and leaks or disappears | `NOT NULL REFERENCES platform.tenant` |
| 3 | Foreign key on `customer_id` only | An account can point at another bank's customer | `FOREIGN KEY (tenant_id, customer_id)` |
| 4 | Status list in a `CHECK` | New code = schema change; duplicated everywhere | Lookup table + FK |
| 5 | RLS only on `customers` | `accounts` is unprotected: a query on accounts still leaks | Enable RLS on every tenant table |
| 6 | `current_setting('app.tenant_id')` without `true` | Throws an error when unset instead of failing closed cleanly | `current_setting('app.tenant_id', true)` |
| 7 | App connects as the **owner** | Owners bypass RLS: the policy does nothing | Separate app role (or `FORCE ROW LEVEL SECURITY`) |
| 8 | Plain `SET` with a connection pool | The tenant sticks to the pooled connection and leaks into the next request | `SET LOCAL` inside each transaction |
| 9 | Policy has no `WITH CHECK`, no role, no FOR | Writes aren't checked against the tenant; applies to everyone | `FOR ALL TO app_tenant_user USING ... WITH CHECK ...` |
| 10 | No `updated_at`, no index on `accounts.customer_id`, `balance` has no scale or rule | No incremental loads, slow joins, negative or 10-decimal balances | `updated_at` + trigger, FK index, `numeric(18,2)` + CHECK |

</details>

Add this exercise to your `ai-log.md`.

---

## 11. Practice assignment

**A. Build** (follow the [lab](04-lab-postgresql-multitenant-core-banking.md))

1. Run the setup script, explore with `06_explore_and_test.sql`, and run `07_verify.sql`.

**B. Understand**

2. Customer `T001/C00020` was rejected. Which **two** accounts were rejected *because of it*, and why is that the correct behaviour?
3. Loan `T002/L00016` has a negative principal. Which constraint rejected it? Look at `03_core_tables.sql`: why is the constraint called `ck_loan_amount_principal_positive` and not `ck_loan_principal_positive`? (Hint: PostgreSQL checks CHECK constraints in name order, and the error names the first one that fails.)
4. The wrong join returned **2,657** rows instead of **890**. Explain where the extra 1,767 rows come from. Then explain why the same wrong join returned the right answer (296 rows) under RLS as T002.
5. Why does `platform.current_tenant_id()` return **zero** rows when no tenant is set, instead of all rows? Why is that the safer choice?
6. Run the load a second time (`CALL staging.load_all();`). What does `staging.load_summary` show, and which line of `04_staging_and_load.sql` makes it idempotent?
7. Loan `T002/L00046` has a start date in **2031** and was loaded. Should the source database reject it? Argue one side, and say where else this could be caught (hint: Module 10).

**C. Verify the AI**

8. Do section 10, list your problems **before** opening the answer, and add the entry to `ai-log.md`.

**D. Prove it**

9. Paste the `passed | failed` line of `07_verify.sql` and the output of `SELECT * FROM staging.load_summary;`.

When finished, reply with your answers to **2–9** and **"Module 4 done"**.

---

## 12. Interview questions

1. **How would you design a multi-tenant schema in PostgreSQL?**
   Shared tables with `tenant_id` leading every primary key, foreign keys that include `tenant_id`, lookup tables for codes, RLS policies on every tenant table, and least-privilege roles. Schema- or database-per-tenant for customers that need stronger isolation.

2. **What is row-level security and what are its pitfalls?**
   Policies that filter rows per role/session. Pitfalls: owners, superusers and `BYPASSRLS` roles bypass it; forgetting to enable it on some tables; `SET` instead of `SET LOCAL` with connection pools; not using `WITH CHECK` for writes; policies that return everything when the tenant setting is missing.

3. **Why include `tenant_id` in foreign keys?**
   To make cross-tenant references impossible at the database level, not just unlikely in application code.

4. **CHECK constraints, enums or lookup tables for codes?**
   Lookup tables with foreign keys: data-driven changes, descriptions, reusable by the lake. CHECKs for true invariants (balance ≥ 0), not for lists of business codes.

5. **How do you load messy files into a strict database without losing data?**
   Land them as text in staging, convert and insert through the real constraints, capture rejects with the database's reason and the raw row, upsert idempotently, report counts per run.

6. **How do you make `updated_at` reliable for incremental extraction?**
   A `BEFORE UPDATE` trigger that stamps it when the statement doesn't, an index on it, and awareness of its limits: hard deletes and long-running transactions (use soft deletes, an overlap window, or CDC).

7. **What does `INSERT ... ON CONFLICT DO UPDATE ... WHERE` give you?**
   An atomic upsert. The `WHERE` makes it conditional (only if newer), so duplicates and re-runs don't overwrite newer data. That's idempotency.

8. **Why might the planner ignore your index?**
   For small tables or low-selectivity predicates a sequential scan is cheaper. Check with `EXPLAIN (ANALYZE, BUFFERS)`, keep statistics current (`ANALYZE`), and test at realistic data sizes.

9. **How do you keep a managed PostgreSQL server cheap in dev?**
   Smallest burstable SKU, no HA, minimal storage, stop when idle (and watch the automatic 7-day restart), budget alerts.

10. **How should applications and pipelines authenticate to PostgreSQL on Azure?**
    Not as the admin: dedicated roles with least privilege; secrets in Key Vault, or better Microsoft Entra authentication with managed identities so there's no password at all; TLS required; firewall or private networking.

---

➡️ Next: **[Module 5: Azure SQL with CDC, and Cosmos DB](05-azure-sql-cdc-cosmos-db.md)** (the card platform's change data capture, and NoSQL modelling for payment events)
