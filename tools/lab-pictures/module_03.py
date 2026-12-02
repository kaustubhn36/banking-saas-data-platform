"""Module 3 lab pictures. Rendered by render.py into docs/images/module-03/."""

from render import portal, terminal

IMAGES = {}

P = '<span class="g">you@Azure</span>:<span class="c">~/banking-saas-data-platform</span>$ '

IMAGES["01-run-storage-script"] = terminal("Cloud Shell", '''<span class="g">you@Azure</span>:<span class="c">~</span>$ cd ~/banking-saas-data-platform   <span class="d"># clone it again first if Cloud Shell restarted</span>
''' + P + '''git pull   <span class="r">← 1</span>
''' + P + '''bash scripts/azure/03_storage_lake.sh   <span class="r">← 2</span>
Continue? (yes/no) yes
<span class="y">=== 1. Storage account (ADLS Gen2) ===</span>
created: stfintrustdevkn
Name             Hns    Sku           Tls      PublicBlobAccess
stfintrustdevkn  <span class="g">True</span>   Standard_LRS  TLS1_2   False
<span class="y">=== 3. Containers, one per lake layer ===</span>
created: landing   created: bronze   created: silver   created: gold   created: rejected
<span class="y">=== 4. Identities and role assignments (scope: this storage account) ===</span>
created: id-fintrust-dev-t001-reader (no role on purpose: access will come from ACLs)
assigned: Storage Blob Data Owner -> you
assigned: Storage Blob Data Contributor -> id-fintrust-dev-pipelines
<span class="y">=== 6. Upload ledger files into landing/ (tenant-partitioned folders) ===</span>
  waiting for your storage role to take effect (1/10)...   <span class="r">← 3 normal</span>
uploaded: landing/ledger/tenant_id=T001/year=2026/month=01/transactions_T001_2026-01.csv
<span class="d">... 8 more ledger files ...</span>
uploaded: landing/reference/tenants/tenants.csv
''', "1 Get the latest project · 2 Run the script and type yes · 3 A few \"waiting\" lines are normal")

IMAGES["02-storage-overview"] = portal(
 "Home › rg-fintrust-dev › stfintrustdevkn", "stfintrustdevkn | Overview",
 '''<div class="cols"><div class="nav"><div class="on">Overview</div><div>Access control (IAM)</div><div>Storage browser</div><div class="grp">Data storage</div><div>Containers</div><div class="grp">Data management</div><div>Data protection</div><div>Lifecycle management</div></div>
 <div class="main"><div class="muted" style="margin-bottom:8px">Properties tab</div>
 <table style="width:auto">
 <tr><td><b>Hierarchical namespace</b><span class="m">1</span></td><td class="hl"><b>Enabled</b></td></tr>
 <tr><td><b>Replication</b><span class="m">2</span></td><td>Locally-redundant storage (LRS)</td></tr>
 <tr><td><b>Minimum TLS version</b></td><td>Version 1.2</td></tr>
 <tr><td><b>Allow Blob anonymous access</b><span class="m">3</span></td><td class="hl">Disabled</td></tr>
 <tr><td><b>Data Lake Storage endpoint</b></td><td>https://stfintrustdevkn.dfs.core.windows.net/</td></tr></table>
 <div class="note"><b>Hierarchical namespace: Enabled</b> is what makes this ADLS Gen2.<br>
 If it says <b>Disabled</b>, the account was created without it and must be recreated (see Common errors).</div></div></div>''',
 "1 Hierarchical namespace Enabled · 2 LRS (cheapest, dev) · 3 No anonymous access")

IMAGES["03-containers"] = portal(
 "Home › stfintrustdevkn › Containers", "stfintrustdevkn | Containers",
 '''<table class="hl" style="width:900px"><tr><th>Name</th><th>Anonymous access level</th><th>Lease state</th></tr>
 <tr><td>bronze</td><td>Private</td><td>Available</td></tr>
 <tr><td>gold</td><td>Private</td><td>Available</td></tr>
 <tr><td>landing</td><td>Private</td><td>Available</td></tr>
 <tr><td>rejected</td><td>Private</td><td>Available</td></tr>
 <tr><td>silver</td><td>Private</td><td>Available</td></tr></table><span class="m">1</span>
 <div class="note">One container per lake layer. All <b>Private</b>: nobody can read anything without an identity and a permission.<br>
 Only <b>landing</b> has files for now. Bronze, Silver, Gold and Rejected are filled by Spark in Modules 9–11.</div>''',
 "1 Five containers, all Private")

IMAGES["04-storage-browser"] = portal(
 "Home › stfintrustdevkn › Storage browser › Blob containers › landing", "stfintrustdevkn | Storage browser",
 '''<div style="margin-bottom:10px">Authentication method: <span class="input hl" style="min-width:0">Microsoft Entra user account</span><span class="m">1</span></div>
 <div class="crumb" style="color:#1b1b1b">landing / ledger / tenant_id=T001 / year=2026 / month=01 <span class="m">2</span></div>
 <table style="width:1000px"><tr><th>Name</th><th>Type</th><th>Size</th></tr>
 <tr><td class="hl">📄 transactions_T001_2026-01.csv</td><td>Block blob</td><td>51 KiB</td></tr></table><span class="m">3</span>
 <h2>Folders in landing/ledger</h2>
 <div><span class="tag">📁 tenant_id=T001</span><span class="tag">📁 tenant_id=T002</span><span class="tag">📁 tenant_id=T003</span></div>
 <div class="note">If you see <b>Access key</b> as the authentication method, switch it to <b>Microsoft Entra user account</b>: you then browse with your own role, not the account's master key.</div>''',
 "1 Use your Entra account, not the access key · 2 Click down through the tenant folders · 3 One file per tenant per month")

IMAGES["05-storage-iam"] = portal(
 "Home › stfintrustdevkn › Access control (IAM) › Role assignments", "stfintrustdevkn | Access control (IAM)",
 '''<table><tr><th>Name</th><th>Type</th><th>Role</th><th>Scope</th></tr>
 <tr><td>👤 You</td><td>User</td><td class="hl"><b>Storage Blob Data Owner</b><span class="m">1</span></td><td>This resource</td></tr>
 <tr><td>🔑 id-fintrust-dev-pipelines</td><td>Managed identity</td><td class="hl"><b>Storage Blob Data Contributor</b><span class="m">2</span></td><td>This resource</td></tr>
 <tr><td>👤 You</td><td>User</td><td>Owner</td><td class="muted">Subscription (inherited)</td></tr></table>
 <div class="note"><b>Owner</b> (data) lets you read, write <b>and set ACLs</b>. <b>Contributor</b> lets pipelines read and write.<br>
 Notice <b>id-fintrust-dev-t001-reader is not in this list</b> <span class="m">3</span>: it has no Azure role at all. Its only access will come from folder ACLs.</div>''',
 "1 You: Storage Blob Data Owner · 2 Pipelines identity: Contributor · 3 The reader has no role")

IMAGES["06-acl-execute"] = portal(
 "Home › stfintrustdevkn › Storage browser › landing › Manage ACL", "Manage ACL: landing  (then the same for ledger)",
 '''<div class="muted" style="margin-bottom:8px">Tabs: <b style="color:#0f6cbd">Access permissions</b> · Default permissions</div>
 <div style="margin-bottom:10px"><span class="btn2 hl">+ Add principal</span><span class="m">1</span> <span class="muted">search: id-fintrust-dev-t001-reader → Select</span></div>
 <table style="width:1000px"><tr><th>Security principal</th><th>Read</th><th>Write</th><th>Execute</th></tr>
 <tr><td>Owner: $superuser</td><td><span class="chk">✓</span></td><td><span class="chk">✓</span></td><td><span class="chk">✓</span></td></tr>
 <tr><td>Owning group: $superuser</td><td><span class="chk">✓</span></td><td></td><td><span class="chk">✓</span></td></tr>
 <tr><td>Other</td><td></td><td></td><td></td></tr>
 <tr class="hl"><td>🔑 id-fintrust-dev-t001-reader</td><td><span class="dot"></span></td><td><span class="dot"></span></td><td><span class="chk">✓</span><span class="m">2</span></td></tr></table>
 <div style="margin-top:14px"><span class="btn hl">Save</span><span class="m">3</span></div>
 <div class="note"><b>Execute only</b> = "may pass through this folder", not list or read it.<br>
 Do this on the <b>landing</b> container and again on the <b>ledger</b> folder. Don't touch the tenant folders here.</div>''',
 "1 Add the reader identity · 2 Tick Execute only · 3 Save · then repeat on ledger")

IMAGES["07-acl-recursive"] = terminal("Cloud Shell", P + '''source scripts/azure/config.sh
''' + P + '''READER=$(az identity show -g "$RG" -n "$UAMI_T001_READER" --query principalId -o tsv)
''' + P + '''az storage fs access update-recursive --file-system landing --path "ledger/tenant_id=T001" \\
    --acl "user:$READER:r-x,default:user:$READER:r-x" --account-name "$STORAGE" --auth-mode login   <span class="r">← 1</span>
{
  "continuation": null,
  "counters": {
    "directoriesSuccessful": <span class="g">5</span>,   <span class="r">← 2</span>
    "failureCount": <span class="g">0</span>,
    "filesSuccessful": <span class="g">3</span>
  }
}
''', "1 Give r-x (now) and default r-x (future files) on T001 and everything below it · 2 5 folders + 3 files, 0 failures")

IMAGES["08-acl-check"] = portal(
 "Home › stfintrustdevkn › Storage browser › landing › ledger", "Manage ACL: tenant_id=T001  vs  tenant_id=T002",
 '''<div class="cols"><div class="main"><h2>tenant_id=T001 <span class="m">1</span></h2>
 <table><tr><th>Principal</th><th>R</th><th>W</th><th>X</th></tr>
 <tr class="hl"><td>🔑 id-fintrust-dev-t001-reader</td><td><span class="chk">✓</span></td><td></td><td><span class="chk">✓</span></td></tr></table>
 <div class="muted" style="margin-top:6px">Default permissions tab: the same entry (for next month's files)</div></div>
 <div class="main"><h2>tenant_id=T002 <span class="m">2</span></h2>
 <table><tr><th>Principal</th><th>R</th><th>W</th><th>X</th></tr>
 <tr><td class="muted">(no entry for the reader)</td><td></td><td></td><td></td></tr></table></div></div>
 <div class="note">The reader can pass through <b>landing</b> and <b>ledger</b>, and read <b>only Northwind Bank (T001)</b>.<br>
 Contoso (T002) and Fabrikam (T003) are invisible to it: tenant isolation in the storage layer.</div>''',
 "1 T001: reader has Read + Execute · 2 T002: reader has nothing")

IMAGES["09-protection-lifecycle"] = portal(
 "Home › stfintrustdevkn › Data management", "Data protection  ·  Lifecycle management",
 '''<div class="cols"><div class="main"><h2>Data protection <span class="m">1</span></h2>
 <div class="radio"><span class="chk">✓</span> Enable soft delete for blobs · <b>7</b> days</div>
 <div class="radio"><span class="chk">✓</span> Enable soft delete for containers · <b>7</b> days</div>
 <div class="muted">Versioning and point-in-time restore are not available with hierarchical namespace.</div></div>
 <div class="main"><h2>Lifecycle management <span class="m">2</span></h2>
 <table><tr><th>Rule</th><th>Action</th></tr>
 <tr><td>landing-cool-then-delete</td><td>Cool after 30 days · delete after 180</td></tr>
 <tr><td>rejected-delete-after-90-days</td><td>Delete after 90 days</td></tr></table></div></div>
 <div class="note">Look, don't change. Soft delete protects against mistakes; lifecycle rules keep old files from costing Hot-tier prices forever.</div>''',
 "1 Soft delete on (7 days) · 2 Two lifecycle rules")

IMAGES["10-verify-output"] = terminal("Cloud Shell", P + '''bash scripts/azure/04_verify_storage.sh   <span class="r">← 1</span>
Checking Module 3 data lake: stfintrustdevkn

<span class="g">PASS</span>  storage account stfintrustdevkn exists
<span class="g">PASS</span>  hierarchical namespace (ADLS Gen2) enabled
<span class="g">PASS</span>  public blob access disabled                 <span class="d">... TLS, HTTPS, LRS, soft delete</span>
<span class="g">PASS</span>  container landing                           <span class="d">... and the other 4</span>
<span class="g">PASS</span>  lifecycle policy rules
<span class="g">PASS</span>  you: Storage Blob Data Owner on the account
<span class="g">PASS</span>  id-fintrust-dev-t001-reader has NO Azure role (access only via ACL)
<span class="g">PASS</span>  files in landing/ (9 ledger + tenants.csv)
<span class="g">PASS</span>  ACL: reader can read tenant_id=T001
<span class="g">PASS</span>  ACL: reader has no access to tenant_id=T002 (tenant isolation)
<span class="g">PASS</span>  ACL: reader can traverse ledger/ (execute only)

Result: 23 passed, 0 warnings, <span class="g">0 failed</span>   <span class="r">← 2</span>
Module 3 data lake looks good.
''', "1 Run the checks · 2 Goal: 0 failed")

IMAGES["11-demo-output"] = terminal("PowerShell · banking-saas-data-platform", '''PS C:\\Projects\\banking-saas-data-platform&gt; git pull; pip install -r scripts/python/requirements.txt   <span class="r">← 1</span>
PS C:\\Projects\\banking-saas-data-platform&gt; python scripts/python/file_formats_demo.py   <span class="r">← 2</span>
<span class="y">=== 1. Read 9 ledger CSV files ===</span>
rows: 4504   columns: 12   files: 9
rows whose tenant_id doesn't match the file's tenant: 1
   T200253 says T003 but is in transactions_T002_2026-02.csv
<span class="y">=== 3. Write CSV, JSON Lines, Parquet and Delta ===</span>   <span class="r">← 3</span>
format                     bytes   vs CSV
CSV                      458,931    100%
JSON Lines             1,273,982    278%
Parquet (1 file)         108,759     24%
Parquet (by tenant)      155,753     34%
Delta (by tenant)        130,935     29%
<span class="y">=== 5. Read less: column pruning and partition pruning ===</span>
read only 2 of 11 columns: 4504 rows x 2 columns
tenant_id = 'T002': 1500 rows from 1 of 3 files
<span class="y">=== 6. Delta Lake: update, history, time travel ===</span>
T001/T100293 status today: REVERSED   at version 0 (time travel): SUCCESS
''', "1 Get the new files and packages · 2 Run the demo · 3 Same data, very different sizes", vs=True)

IMAGES["12-delta-log"] = portal(
 "VS Code › Explorer › local_lake / delta / transactions", "Inside a Delta table",
 '''<div class="cols"><div class="nav" style="width:420px;font-family:'Liberation Mono',monospace;font-size:15px">
 <div>📁 local_lake/delta/transactions</div>
 <div style="padding-left:26px" class="hl">📁 _delta_log <span class="m">1</span></div>
 <div style="padding-left:52px">00000000000000000000.json</div>
 <div style="padding-left:52px" class="on">00000000000000000001.json</div>
 <div style="padding-left:26px">📁 tenant_id=T001 <span class="m">2</span></div>
 <div style="padding-left:52px">part-…-3e0f….parquet <span class="muted">(old)</span></div>
 <div style="padding-left:52px">part-…-04c7….parquet <span class="muted">(new)</span></div>
 <div style="padding-left:26px">📁 tenant_id=T002</div><div style="padding-left:26px">📁 tenant_id=T003</div></div>
 <div class="main"><h2>00000000000000000001.json <span class="m">3</span></h2>
 <div class="term" style="min-height:0;font-size:14px;white-space:pre-wrap">{"commitInfo":{"operation":"UPDATE","operationParameters":
   {"predicate":"tenant_id = 'T001' AND transaction_id = 'T100293'"} ...}}
{"add":{"path":"tenant_id=T001/part-…-04c7….parquet", ...}}
{"remove":{"path":"tenant_id=T001/part-…-3e0f….parquet", ...}}</div>
 <div class="note">To "update one row", Delta wrote a <b>new</b> T001 file and logged <b>remove old, add new</b>.<br>
 The old file stays on disk, which is how <b>time travel</b> to version 0 still works (until VACUUM).</div></div></div>''',
 "1 The transaction log · 2 Old and new Parquet file for T001 · 3 Commit 1: add + remove")
