# Module 4 Lab: PostgreSQL Multi-Tenant Core-Banking Database, Step by Step

> **Who is this for?** Complete beginners. Follow the steps in order, one at a time.
> **Time:** about 1.5–2 hours · **Cost:** the server costs money **while it runs**. Step 10 stops it: don't skip it.
> **Theory first?** Multi-tenant keys, lookup tables, the load design and row-level security are explained in [Module 4](04-postgresql-multitenant-core-banking.md). This page is only the hands-on part.
> **Before you start:** Modules 2 and 3 are done (`02_verify_foundation.sh` and `04_verify_storage.sh` show 0 failed).

## How to read the pictures

The pictures are **simplified illustrations** of the Azure portal, Cloud Shell and VS Code, not real screenshots, so your screen may look a little different. The **names of menus, buttons and fields are the same**.

| Symbol | Meaning |
|---|---|
| 🔴 **1**, **2**, **3** | Red numbered circles: click or fill in that place, in that order |
| ✅ **Check** | What you should see when the step worked |
| ⚠️ **If it fails** | The most common problem and the fix |
| 🔒 **Secret** | Never screenshot, paste into chat, or commit this value |

---

## Progress checklist

- [ ] Step 1: Get the latest project in Cloud Shell
- [ ] Step 2: Create the server and load the data
- [ ] Step 3: Look at the server in the portal
- [ ] Step 4: Check the firewall and the database
- [ ] Step 5: Connect with psql
- [ ] Step 6: Read the load results and the rejects
- [ ] Step 7: Test row-level security
- [ ] Step 8 (optional): Connect from your laptop
- [ ] Step 9: Run the verification script
- [ ] Step 10: Stop the server
- [ ] Step 11: Verify the AI, then report back

---

## Step 1: Get the latest project in Cloud Shell

Open **Cloud Shell** (Bash). As in every module:

```bash
cd ~
git clone https://github.com/kaustubhn36/banking-saas-data-platform.git 2>/dev/null || true
cd ~/banking-saas-data-platform && git pull
```

✅ **Check:** the prompt ends in `banking-saas-data-platform`, and `ls sql/postgres` lists six `.sql` files.

---

## Step 2: Create the server and load the data

Read the script first (`less scripts/azure/05_postgres.sh`, `q` to quit), then:

```bash
bash scripts/azure/05_postgres.sh
```

![Run the PostgreSQL script](images/module-04/01-run-postgres-script.png)

1. Type `yes` (🔴 1).
2. **Creating the server takes 5–10 minutes** (🔴 2). Leave the tab open. If Cloud Shell times out, open it again, repeat Step 1 and re-run the script: it continues where it stopped.
3. The script then adds a firewall rule for this Cloud Shell session, creates the `corebanking` database, applies `01`–`05`, and loads the five CSV files.

✅ **Check:** the final table (🔴 3):

| table_name | rows_read | rows_inserted | rows_updated | rows_skipped | rows_rejected |
|---|---|---|---|---|---|
| platform.tenant | 3 | 3 | 0 | 0 | 0 |
| core.branch | 19 | 18 | 0 | 1 | 0 |
| core.customer | 603 | 596 | 1 | 1 | 5 |
| core.account | 901 | 890 | 0 | 1 | 10 |
| core.loan | 150 | 146 | 0 | 0 | 4 |

⚠️ **If it fails:**

| Message | What to do |
|---|---|
| `LocationIsOfferRestricted` or "restricted from provisioning in this region" | Try another region for the server only: `PG_LOCATION=southindia bash scripts/azure/05_postgres.sh`. If that works, put `PG_LOCATION="${PG_LOCATION:-southindia}"` in `config.sh` on your laptop, commit and push |
| `(SkuNotAvailable) Specified SKU is not supported in this region` | Usually Azure has no spare capacity for that size there right now, even if it is listed. The failed server is deleted by Azure (state `Dropping`); the script waits for that. Then try the next size up, `PG_SKU=Standard_B2s bash scripts/azure/05_postgres.sh` (about twice the cost), or another region: `PG_LOCATION=northeurope bash scripts/azure/05_postgres.sh`. To see which sizes a region lists for you: `az postgres flexible-server list-skus --location centralindia --query "[0] \| (supportedFlexibleServerEditions \|\| supportedServerEditions)[?name=='Burstable'] \| [0] \| (supportedServerSkus \|\| supportedSkus)[].name" -o tsv` |
| `The location is restricted from performing this operation` | Your subscription is blocked from that region. Check a region with `az postgres flexible-server list-skus --location <region> --query "[0].reason" -o tsv`: empty means allowed. Pick an allowed region, or open a support request (Service and subscription limits) to unblock one |
| `Firewall rule operations are not supported for a server without public access enabled` | The server was created by an older version of the script (`--public-access None` now means Disabled). Run `git pull` and run the script again: it switches public access on, still with no open rules |
| "version 17 ... not supported" | `PG_VERSION=16 bash scripts/azure/05_postgres.sh` (and the same edit in `config.sh`) |
| "Can't read secret pg-admin-password" | Module 2's Key Vault step didn't finish: re-run `01_foundation.sh` |
| A server with that name already exists (someone else's) | Edit the `PG_SERVER` line in `config.sh`, e.g. `psql-fintrust-dev-kn7` |

---

## Step 3: Look at the server in the portal

![Server overview](images/module-04/02-server-overview.png)

Portal → **Resource groups** → `rg-fintrust-dev` → `psql-fintrust-dev-kn`.

✅ **Check** on **Overview**:

- **Status: Ready** (🔴 1).
- **PostgreSQL version: 17** (🔴 2).
- **Compute + storage: Burstable, B1ms, 32 GiB** (🔴 3).
- Note the **Server name** (`psql-fintrust-dev-kn.postgres.database.azure.com`) and the **Administrator login** (`fintrustadmin`).

Also open **Settings → Compute + storage** and **High availability** (off) and **Backup and restore** (7 days) just to see them. Don't change anything.

---

## Step 4: Check the firewall and the database

![Networking](images/module-04/03-networking.png)

1. **Settings → Networking**.

   ✅ **Check:** **Public access** is allowed, with **one firewall rule**, `cloudshell`, for a single IP address (🔴 1). No rule covers `0.0.0.0 – 255.255.255.255` (🔴 2).

   The rule allows only your current Cloud Shell session. A new session gets a new IP: re-running `05_postgres.sh` updates the rule.

![Databases](images/module-04/04-databases.png)

2. **Settings → Databases**.

   ✅ **Check:** `corebanking` is listed (🔴 1), next to the system databases `postgres`, `azure_maintenance` and `azure_sys`.

---

## Step 5: Connect with psql

In Cloud Shell, from the project folder:

```bash
source scripts/azure/config.sh
export PGHOST="$PG_SERVER.postgres.database.azure.com" PGDATABASE="$PG_DB" PGUSER="$PG_ADMIN_USER" PGSSLMODE=require
export PGPASSWORD=$(az keyvault secret show --vault-name "$KV" --name "$SECRET_PG_ADMIN" --query value -o tsv)
psql
```

🔒 The password goes from Key Vault into a variable. It's never shown. Don't `echo $PGPASSWORD`.

![psql connect](images/module-04/05-psql-connect.png)

✅ **Check:** the prompt becomes `corebanking=>` (🔴 1). Try:

```sql
\dn                          -- schemas: core, platform, ref, staging, util
\dt core.*                   -- the four core tables
\d core.account              -- columns, keys, CHECKs, foreign keys, indexes, triggers
SELECT * FROM ref.account_type;
```

Look at `\d core.account` carefully (🔴 2): the primary key `(tenant_id, account_id)`, foreign keys that include `tenant_id`, and the named CHECK constraints. That's section 4.3 of the theory.

---

## Step 6: Read the load results and the rejects

Still in `psql`, run the first sections of `sql/postgres/06_explore_and_test.sql`. Open the file in the Cloud Shell editor (`code sql/postgres/06_explore_and_test.sql`) and copy one section at a time, or run all of it with `\i sql/postgres/06_explore_and_test.sql` and scroll.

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

## Step 7: Test row-level security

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

⚠️ If you see all tenants, you forgot `SET ROLE app_tenant_user`: the admin **owns** the tables, and owners bypass RLS.

Finish with sections 8–9 (the `updated_at` trigger test, rolled back, and the `EXPLAIN` plans), then type `\q` to leave psql.

---

## Step 8 (optional): Connect from your laptop

Use any PostgreSQL tool you like (VS Code's **PostgreSQL** extension, DBeaver, pgAdmin).

**8.1 Allow your laptop's IP.** Portal → server → **Networking** → **+ Add current client IP address** → **Save**. (It adds a rule for the IP your browser is using.)

**8.2 Copy the password to the clipboard without showing it.** In PowerShell on your laptop:

```powershell
az keyvault secret show --vault-name kv-fintrust-dev-kn --name pg-admin-password --query value -o tsv | Set-Clipboard
```

![Laptop connection](images/module-04/08-laptop-connection.png)

**8.3 Create the connection** (🔴 1–4):

| Field | Value |
|---|---|
| Server / Host | `psql-fintrust-dev-kn.postgres.database.azure.com` |
| Port | `5432` |
| Database | `corebanking` |
| User | `fintrustadmin` |
| Password | paste (**Ctrl+V**), and leave **Save password** unticked |
| SSL mode | `require` |

Then clear the clipboard: `Set-Clipboard -Value $null`.

✅ **Check:** you can browse the `core` schema and run the queries from Step 6.

> 🔒 In a real company, people don't log in as the admin from laptops. You'd sign in with your Microsoft Entra account instead (no database password). We use the admin here only to keep the setup short.

---

## Step 9: Run the verification script

Back in Cloud Shell (project folder):

```bash
bash scripts/azure/06_verify_postgres.sh
```

![Verify output](images/module-04/09-verify-output.png)

✅ **Check:** **0 failed** (🔴 2). It checks the server settings, the firewall, the row counts, the rejects, RLS behaviour and the indexes, without printing any secret.

⚠️ "can't connect": new Cloud Shell session, new IP. Re-run `bash scripts/azure/05_postgres.sh` (safe), then this script again.

---

## Step 10: Stop the server

```bash
bash scripts/azure/pg_power.sh stop
bash scripts/azure/pg_power.sh status
```

![Stop the server](images/module-04/10-stop-server.png)

✅ **Check:** state **Stopped** (🔴 2). A stopped server costs only its storage.

- Start it again when you need it: `bash scripts/azure/pg_power.sh start` (1–3 minutes).
- ⚠️ Azure **automatically restarts** a stopped server after **7 days**. Run `pg_power.sh status` once a week, and watch your budget alerts.

---

## Step 11: Verify the AI, then report back

1. Do **section 10** of the [theory page](04-postgresql-multitenant-core-banking.md#10-verify-the-ai): list the problems **before** opening the answer.
2. Add an entry to `ai-log.md`, then on your laptop:

   ```powershell
   git add ai-log.md
   git commit -m "Module 4: AI log entry"
   git push
   ```

3. Reply with your answers to **questions 2–9** from [section 11](04-postgresql-multitenant-core-banking.md#11-practice-assignment), including the last 8 lines of `06_verify_postgres.sh` and the `load_summary` output, then **"Module 4 done"**.

---

## Cost and clean-up

| Resource | Cost |
|---|---|
| PostgreSQL B1ms compute | Per hour **while running**: stop it after every session |
| 32 GB storage + backups | Small monthly charge, also while stopped |
| Firewall rules, roles, the database itself | Free |

**Don't delete the server:** Modules 7 and 8 extract from it. Just keep it **stopped** when you're not using it.
