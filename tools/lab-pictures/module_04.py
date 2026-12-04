"""Module 4 lab pictures. Rendered by render.py into docs/images/module-04/."""

from render import portal, terminal

IMAGES = {}

P = '<span class="g">you@Azure</span>:<span class="c">~/banking-saas-data-platform</span>$ '
Q = '<span class="c">corebanking=&gt;</span> '

IMAGES["01-run-postgres-script"] = terminal("Cloud Shell", P + '''bash scripts/azure/05_postgres.sh
Server: psql-fintrust-dev-kn (centralindia)  Database: corebanking  Admin: fintrustadmin (password from Key Vault)
Continue? (yes/no) yes   <span class="r">← 1</span>
<span class="y">=== 1. PostgreSQL flexible server (first time: 5–10 minutes) ===</span>
created: psql-fintrust-dev-kn   <span class="r">← 2 wait</span>
Name                  State  Version  Sku            StorageGB  Ha
psql-fintrust-dev-kn  Ready  17       Standard_B1ms  32         Disabled
<span class="y">=== 2. Firewall: allow this Cloud Shell session ===</span>
<span class="y">=== 3. Database corebanking ===</span>          created: corebanking
<span class="y">=== 4. Schema: sql/postgres/01..05 ===</span>     applied: 01 … 05
<span class="y">=== 5. Load the CSV files ===</span>
   table_name    | rows_read | rows_inserted | rows_updated | rows_skipped | rows_rejected   <span class="r">← 3</span>
-----------------+-----------+---------------+--------------+--------------+---------------
 platform.tenant |         3 |             3 |            0 |            0 |             0
 core.branch     |        19 |            18 |            0 |            1 |             0
 core.customer   |       603 |           596 |            1 |            1 |             5
 core.account    |       901 |           890 |            0 |            1 |            10
 core.loan       |       150 |           146 |            0 |            0 |             4
''', "1 Type yes · 2 Server creation takes 5–10 minutes · 3 The load summary")

IMAGES["02-server-overview"] = portal(
 "Home › rg-fintrust-dev › psql-fintrust-dev-kn", "psql-fintrust-dev-kn | Overview",
 '''<div class="cols"><div class="nav"><div class="on">Overview</div><div>Access control (IAM)</div><div class="grp">Settings</div><div>Compute + storage</div><div>Networking</div><div>Databases</div><div>High availability</div><div>Backup and restore</div></div>
 <div class="main"><table style="width:auto">
 <tr><td><b>Status</b><span class="m">1</span></td><td class="hl"><b>Ready</b></td></tr>
 <tr><td><b>Server name</b></td><td>psql-fintrust-dev-kn.postgres.database.azure.com</td></tr>
 <tr><td><b>Administrator login</b></td><td>fintrustadmin</td></tr>
 <tr><td><b>PostgreSQL version</b><span class="m">2</span></td><td class="hl">17</td></tr>
 <tr><td><b>Configuration</b><span class="m">3</span></td><td class="hl">Burstable, B1ms, 1 vCore, 2 GiB RAM, 32 GiB storage</td></tr>
 <tr><td><b>High availability</b></td><td>Not enabled</td></tr></table>
 <div class="note">Burstable B1ms is the smallest size: fine for learning, not for production.<br>
 This server costs money <b>while it's running</b>. You'll stop it in Step 10.</div></div></div>''',
 "1 Status Ready · 2 Version 17 · 3 Burstable B1ms, 32 GiB")

IMAGES["03-networking"] = portal(
 "Home › psql-fintrust-dev-kn › Networking", "psql-fintrust-dev-kn | Networking",
 '''<div class="field"><span class="l">Connectivity method</span>Public access (allowed IP addresses)</div>
 <h2>Firewall rules</h2>
 <table class="hl" style="width:1000px"><tr><th>Firewall rule name</th><th>Start IP address</th><th>End IP address</th></tr>
 <tr><td>cloudshell</td><td>20.xx.xx.xx</td><td>20.xx.xx.xx</td></tr></table><span class="m">1</span>
 <div style="margin-top:12px"><span class="btn2">+ Add current client IP address</span> <span class="btn2">+ Add 0.0.0.0 - 255.255.255.255</span><span class="m">2</span></div>
 <div class="note">One rule, one IP: only your current Cloud Shell session can connect.<br>
 <b>Never</b> add 0.0.0.0 – 255.255.255.255: that opens the database to the whole internet.<br>
 Step 8 uses <b>Add current client IP address</b> for your laptop.</div>''',
 "1 One rule for this Cloud Shell IP · 2 Never open it to the whole internet")

IMAGES["04-databases"] = portal(
 "Home › psql-fintrust-dev-kn › Databases", "psql-fintrust-dev-kn | Databases",
 '''<table style="width:800px"><tr><th>Name</th><th>Charset</th><th>Collation</th></tr>
 <tr class="hl"><td><b>corebanking</b><span class="m">1</span></td><td>UTF8</td><td>en_US.utf8</td></tr>
 <tr><td class="muted">azure_maintenance</td><td>UTF8</td><td>en_US.utf8</td></tr>
 <tr><td class="muted">azure_sys</td><td>UTF8</td><td>en_US.utf8</td></tr>
 <tr><td class="muted">postgres</td><td>UTF8</td><td>en_US.utf8</td></tr></table>
 <div class="note"><b>corebanking</b> is ours. The others belong to PostgreSQL and Azure: leave them alone.</div>''',
 "1 The corebanking database")

IMAGES["05-psql-connect"] = terminal("Cloud Shell", P + '''source scripts/azure/config.sh
''' + P + '''export PGHOST="$PG_SERVER.postgres.database.azure.com"
''' + P + '''export PGDATABASE="$PG_DB" PGUSER="$PG_ADMIN_USER" PGSSLMODE=require
''' + P + '''export PGPASSWORD=$(az keyvault secret show --vault-name "$KV" \\
    --name "$SECRET_PG_ADMIN" --query value -o tsv)   <span class="d"># never echoed</span>
''' + P + '''psql
psql (17.x)
SSL connection (protocol: TLSv1.3, ...)
''' + Q + '''\\d core.account   <span class="r">← 1</span>
                       Table "core.account"
Indexes:
    "pk_account" PRIMARY KEY, btree (tenant_id, account_id)   <span class="r">← 2</span>
    "ix_account_customer" btree (tenant_id, customer_id)
    "ix_account_updated_at" btree (updated_at)
Check constraints:
    "ck_account_balance_not_negative" CHECK (current_balance &gt;= 0::numeric)
Foreign-key constraints:
    "fk_account_customer" FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customer(tenant_id, customer_id)
    "account_currency_code_fkey" FOREIGN KEY (currency_code) REFERENCES ref.currency(currency_code)
Policies:
    POLICY "tenant_isolation" TO app_tenant_user USING (tenant_id = platform.current_tenant_id())
Triggers: trg_touch_updated_at BEFORE UPDATE ...
''', "1 Connected: the prompt is corebanking=> · 2 Composite key, tenant-aware FK, named CHECK, RLS policy, trigger")

IMAGES["06-rejects"] = terminal("Cloud Shell · psql", Q + '''SELECT table_name, tenant_id, business_key, constraint_name, left(reason, 60) ...
  table_name   | tenant_id | business_key |         constraint_name           | reason   <span class="r">← 1</span>
---------------+-----------+--------------+-----------------------------------+----------------------------------------------
 core.account  | T001      | A000008      | fk_account_customer               | violates foreign key constraint "fk_account_c…
 core.account  | T001      | A000020      | fk_account_customer               | violates foreign key …   <span class="r">← 3 orphan of C00020</span>
 core.account  | T001      | A000038      |                                   | null value in column "account_status_code" …
 core.account  | T001      | A000232      | fk_account_customer               | violates foreign key …   <span class="r">← 3</span>
 core.account  | T002      | A000018      | ck_account_balance_not_negative   | violates check constraint …   <span class="r">← 2</span>
 core.account  | T002      | A000048      | account_currency_code_fkey        | violates foreign key constraint …
 core.account  | T003      | A000058      |                                   | date/time field value out of range: "2026-13-01"
 core.customer |           | C00070       |                                   | null value in column "tenant_id" …
 core.customer | T001      | C00020       |                                   | date/time field value out of range: "1990-02-30"
 core.customer | T002      | C00025       | ck_customer_born_before_joining   | violates check constraint …
 core.customer | T002      | C00050       | fk_customer_home_branch           | violates foreign key constraint …
 core.customer | T003      | C00055       |                                   | date_of_birth "15/08/1985" is not in yyyy-MM-dd format
 core.loan     | T001      | L00006       | fk_loan_customer                  | violates foreign key constraint …
 core.loan     | T002      | L00016       | ck_loan_amount_principal_positive | violates check constraint …
<span class="d"> ... 19 rows in total</span>
''', "1 Every reject has the database's own reason · 2 Usually the constraint name · 3 Children of a rejected customer")

IMAGES["07-rls-demo"] = terminal("Cloud Shell · psql", Q + '''-- wrong join vs right join
             query                    | count
--------------------------------------+-------
 wrong join (customer_id only)        |  2657   <span class="r">← 1</span>
 right join (tenant_id + customer_id) |   890
''' + Q + '''SET ROLE app_tenant_user;
''' + Q + '''SELECT count(*) FROM core.customer;
 count
-------
     0     <span class="r">← 2 no tenant set: fail closed</span>
''' + Q + '''SET app.tenant_id = 'T002';
''' + Q + '''SELECT tenant_id, count(*) FROM core.customer GROUP BY tenant_id;
 tenant_id | count
-----------+-------
 T002      |   198   <span class="r">← 3 only Contoso</span>
''' + Q + '''SELECT count(*) FROM core.customer WHERE tenant_id = 'T001';
 count
-------
     0
''' + Q + '''RESET app.tenant_id; RESET ROLE;
''', "1 The cross-tenant bug, measured · 2 No tenant, no rows · 3 Only the current tenant's rows")

IMAGES["08-laptop-connection"] = portal(
 "VS Code › PostgreSQL › Add connection", "Connection dialog (VS Code / DBeaver)",
 '''<div class="field"><span class="l">Server name / Host</span><span class="input hl">psql-fintrust-dev-kn.postgres.database.azure.com</span><span class="m">1</span></div>
 <div class="field"><span class="l">Port</span><span class="input">5432</span></div>
 <div class="field"><span class="l">Database</span><span class="input hl">corebanking</span><span class="m">2</span></div>
 <div class="field"><span class="l">User name</span><span class="input">fintrustadmin</span></div>
 <div class="field"><span class="l">Password</span><span class="input hl">••••••••••••••••••••••••</span><span class="m">3</span><span class="muted" style="margin-left:12px">pasted from the clipboard · Save password: off</span></div>
 <div class="field"><span class="l">SSL mode</span><span class="input hl">require</span><span class="m">4</span></div>
 <div class="note">Before this: <b>Networking → + Add current client IP address → Save</b> in the portal,<br>
 and <code>az keyvault secret show … --query value -o tsv | Set-Clipboard</code> in PowerShell (the password is never shown).<br>
 After connecting: <code>Set-Clipboard -Value $null</code>.</div>''',
 "1 Server · 2 Database corebanking · 3 Paste the password, don't save it · 4 SSL require")

IMAGES["09-verify-output"] = terminal("Cloud Shell", P + '''bash scripts/azure/06_verify_postgres.sh   <span class="r">← 1</span>
Checking Module 4 PostgreSQL: psql-fintrust-dev-kn / corebanking

<span class="g">PASS</span>  server state Ready                       <span class="d">... version, tier, HA, backups</span>
<span class="g">PASS</span>  firewall: 1 rule(s), none open to the whole internet
<span class="g">PASS</span>  connected to corebanking over TLS
<span class="g">PASS</span>  lookup tables in ref
<span class="g">PASS</span>  customers loaded                         <span class="d">... and tenants, branches, accounts, loans</span>
<span class="g">PASS</span>  rows rejected in the latest load
<span class="g">PASS</span>  newer version won (T002/C00065 phone)
<span class="g">PASS</span>  row-level security enabled on tenant tables
<span class="g">PASS</span>  RLS: app role sees 0 rows when no tenant is set
<span class="g">PASS</span>  RLS: app role as T002 sees only T002
<span class="g">PASS</span>  updated_at indexes for incremental loads

Result: 22 passed, 0 warnings, <span class="g">0 failed</span>   <span class="r">← 2</span>
Module 4 database looks good. Stop the server when you're done: bash scripts/azure/pg_power.sh stop
''', "1 Run the checks · 2 Goal: 0 failed")

IMAGES["10-stop-server"] = terminal("Cloud Shell", P + '''bash scripts/azure/pg_power.sh stop   <span class="r">← 1</span>
Stopping psql-fintrust-dev-kn (1–3 minutes)...
Server                State
--------------------  -------
psql-fintrust-dev-kn  <span class="y">Stopped</span>   <span class="r">← 2</span>
''' + P + '''bash scripts/azure/pg_power.sh start   <span class="d"># next time you need it</span>
''', "1 Stop after every study session · 2 Stopped = no compute cost (Azure auto-starts it after 7 days)")

# --- Laptop route (Azure Free Trial edition) ---------------------------------
W = '<span class="g">PS</span> <span class="c">C:\\projects\\banking-saas-data-platform</span>&gt; '
L = '<span class="c">corebanking=#</span> '

IMAGES["11-local-setup"] = terminal("Windows PowerShell", W + '''powershell -ExecutionPolicy Bypass -File scripts\\local\\setup_postgres.ps1   <span class="r">← 1</span>
Server: localhost:5432  User: postgres  Database: corebanking
Password for postgres (not shown): ************
<span class="y">=== 0. Connection and database ===</span>
connected: PostgreSQL 17.2
created: corebanking
<span class="y">=== 1-4. Schema, CSV load, summary (sql/postgres/run_all.psql) ===</span>
COPY 3   COPY 19   COPY 603   COPY 901   COPY 150
   table_name    | rows_read | rows_inserted | rows_updated | rows_skipped | rows_rejected   <span class="r">← 2</span>
-----------------+-----------+---------------+--------------+--------------+---------------
 platform.tenant |         3 |             3 |            0 |            0 |             0
 core.branch     |        19 |            18 |            0 |            1 |             0
 core.customer   |       603 |           596 |            1 |            1 |             5
 core.account    |       901 |           890 |            0 |            1 |            10
 core.loan       |       150 |           146 |            0 |            0 |             4
<span class="y">=== 5. Verification (sql/postgres/07_verify.sql) ===</span>
<span class="d"> ... 17 PASS lines ...</span>
 passed | failed
--------+--------
     17 |      <span class="g">0</span>   <span class="r">← 3</span>
''', "1 One command · 2 The load summary · 3 Goal: 0 failed", vs=True)

IMAGES["12-local-psql"] = terminal("Windows PowerShell · psql", W + '''psql -U postgres -d corebanking
Password for user postgres:
psql (17.2)
''' + L + '''\\d core.account   <span class="r">← 1</span>
                       Table "core.account"
Indexes:
    "pk_account" PRIMARY KEY, btree (tenant_id, account_id)   <span class="r">← 2</span>
    "ix_account_customer" btree (tenant_id, customer_id)
    "ix_account_updated_at" btree (updated_at)
Check constraints:
    "ck_account_balance_not_negative" CHECK (current_balance &gt;= 0::numeric)
Foreign-key constraints:
    "fk_account_customer" FOREIGN KEY (tenant_id, customer_id) REFERENCES core.customer(tenant_id, customer_id)
    "account_currency_code_fkey" FOREIGN KEY (currency_code) REFERENCES ref.currency(currency_code)
Policies:
    POLICY "tenant_isolation" TO app_tenant_user USING (tenant_id = platform.current_tenant_id())
Triggers: trg_touch_updated_at BEFORE UPDATE ...
''', "1 Connected: the prompt is corebanking=# · 2 Composite key, tenant-aware FK, named CHECK, RLS policy, trigger", vs=True)

IMAGES["13-local-verify"] = terminal("Windows PowerShell", W + '''psql -U postgres -d corebanking -f sql/postgres/07_verify.sql
 status |                     check_name                      |     result
--------+-----------------------------------------------------+----------------
 <span class="g">PASS</span>   | schemas platform, ref, core, staging, util          | 5   <span class="r">← 1</span>
 <span class="g">PASS</span>   | lookup tables in ref                                | 9
 <span class="g">PASS</span>   | customers loaded                                    | 596
 <span class="g">PASS</span>   | rows rejected in the latest load                    | 19
 <span class="g">PASS</span>   | newer version won (T002/C00065 phone)               | +91-9000000001
 <span class="g">PASS</span>   | row-level security enabled on tenant tables         | 5
 <span class="g">PASS</span>   | wrong join (customer_id only) returns too many rows | 2657
 <span class="g">PASS</span>   | right join (tenant_id + customer_id)                | 890
 <span class="g">PASS</span>   | RLS: app role sees 0 rows when no tenant is set     | 0
 <span class="g">PASS</span>   | RLS: app role as T002 sees only T002                | T002
<span class="d"> ... 17 checks in total ...</span>
 passed | failed
--------+--------
     17 |      <span class="g">0</span>   <span class="r">← 2</span>
''', "1 One PASS line per check · 2 Goal: 0 failed", vs=True)
