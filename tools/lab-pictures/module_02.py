"""Module 2 lab pictures. Rendered by render.py into docs/images/module-02/."""

from render import portal, terminal, top

IMAGES = {}
IMAGES["01-view-my-access"] = portal(
 "Home › Subscriptions › Your subscription", "Your subscription | Access control (IAM)",
 '''<div class="cols"><div class="nav"><div>Overview</div><div class="on">Access control (IAM) <span class="m">1</span></div><div>Cost Management</div><div>Resource providers</div></div>
 <div class="main"><div><span class="btn2 hl">View my access</span><span class="m">2</span> <span class="btn2">+ Add</span> <span class="btn2">Check access</span></div>
 <h2>My access: assignments for you</h2>
 <table><tr><th>Role</th><th>Scope</th><th>Type</th></tr>
 <tr><td><b class="hl">Owner</b><span class="m">3</span></td><td>This subscription</td><td>Built-in role</td></tr></table>
 <div class="note">You need <b>Owner</b> (or Contributor + User Access Administrator) to create resources <b>and</b> assign roles.<br>
 Owner is a <b>control-plane</b> role: it does not let you read secrets. You'll see why in Step 6.</div></div></div>''',
 "1 Access control (IAM) · 2 View my access · 3 Your role should be Owner")

IMAGES["02-budget-create"] = portal(
 "Home › Cost Management › Budgets › Create budget", "Create budget",
 '''<div class="muted" style="margin-bottom:10px">① Create a budget &nbsp;›&nbsp; ② Set alerts</div>
 <div class="field"><span class="l">Scope</span><span class="input hl">Your subscription</span><span class="m">1</span></div>
 <div class="field"><span class="l">Name</span><span class="input hl">budget-fintrust-monthly</span><span class="m">2</span></div>
 <div class="field"><span class="l">Reset period</span><span class="input">Monthly</span></div>
 <div class="field"><span class="l">Creation date</span><span class="input">today</span></div>
 <div class="field"><span class="l">Expiration date</span><span class="input">two years from now</span></div>
 <div class="field"><span class="l">Amount</span><span class="input hl">2000</span><span class="m">3</span><span class="muted" style="margin-left:14px">in your billing currency (₹ shown as INR)</span></div>
 <div style="margin-top:18px"><span class="btn hl">Next &gt;</span><span class="m">4</span></div>
 <div class="note">A budget <b>warns</b>; it does <b>not</b> stop or delete anything. Pick an amount you'd be unhappy to exceed.</div>''',
 "1 Scope: your subscription · 2 Name: budget-fintrust-monthly · 3 Amount · 4 Next")

IMAGES["03-budget-alerts"] = portal(
 "Home › Cost Management › Budgets › Create budget", "Create budget: Set alerts",
 '''<h2>Alert conditions</h2>
 <table class="hl" style="width:860px"><tr><th>Type</th><th>% of budget</th><th>Action group</th></tr>
 <tr><td>Actual</td><td>50</td><td class="muted">None</td></tr>
 <tr><td>Actual</td><td>80</td><td class="muted">None</td></tr>
 <tr><td>Actual</td><td>100</td><td class="muted">None</td></tr>
 <tr><td>Forecasted</td><td>100</td><td class="muted">None</td></tr></table><span class="m">1</span>
 <div class="field" style="margin-top:20px"><span class="l">Alert recipients (email)</span><span class="input hl">your email address</span><span class="m">2</span></div>
 <div class="field"><span class="l">Language preference</span><span class="input">English</span></div>
 <div style="margin-top:16px"><span class="btn hl">Create</span><span class="m">3</span></div>''',
 "1 Four alert conditions · 2 Your email · 3 Create")

IMAGES["04-cloud-shell-start"] = top() + '''<div class="page"><div class="crumb">Top bar › Cloud Shell icon &gt;_</div>
 <div class="dlg"><h1 style="font-size:24px">Getting started</h1>
 <div class="radio"><span class="dot on"></span><b>No storage account required</b><span class="m">1</span></div>
 <div class="radio"><span class="dot"></span>Mount storage account</div>
 <div class="field"><span class="l">Subscription</span><span class="input hl">Your subscription</span><span class="m">2</span></div>
 <div style="margin-top:16px"><span class="btn hl">Apply</span><span class="m">3</span></div>
 <div class="note">Choose <b>Bash</b> if asked for a shell. Without storage, files you create in Cloud Shell disappear when the session ends. That's fine: the scripts live in GitHub.</div></div></div>
 <div class="legend">1 No storage account required · 2 Your subscription · 3 Apply</div>'''

IMAGES["05-clone-and-config"] = terminal("Cloud Shell", '''<span class="g">you@Azure</span>:<span class="c">~</span>$ git clone https://github.com/kaustubhn36/banking-saas-data-platform.git   <span class="r">← 1</span>
Cloning into 'banking-saas-data-platform'...
<span class="g">you@Azure</span>:<span class="c">~</span>$ cd banking-saas-data-platform
<span class="g">you@Azure</span>:<span class="c">~/banking-saas-data-platform</span>$ grep -E '^(INITIALS|LOCATION|RG|KV|UAMI)=' scripts/azure/config.sh   <span class="r">← 2</span>
INITIALS="${INITIALS:-kn}"
LOCATION="${LOCATION:-centralindia}"
RG="rg-${PROJECT}-${ENV}"
KV="kv-${PROJECT}-${ENV}-${INITIALS}"
UAMI="id-${PROJECT}-${ENV}-pipelines"
<span class="g">you@Azure</span>:<span class="c">~/banking-saas-data-platform</span>$ az account show --query "{subscription:name, user:user.name}" -o table   <span class="r">← 3</span>
Subscription          User
--------------------  ---------------------
Your subscription     you@example.com
''', "1 Clone the repo · 2 Check the names (edit INITIALS only if a name is taken) · 3 Confirm the subscription")

IMAGES["06-run-foundation"] = terminal("Cloud Shell", '''<span class="g">you@Azure</span>:<span class="c">~/banking-saas-data-platform</span>$ bash scripts/azure/01_foundation.sh   <span class="r">← 1</span>
Create these in the subscription shown above? (yes/no) yes   <span class="r">← 2</span>

<span class="y">=== 1. Resource group + tags ===</span>
created: rg-fintrust-dev
<span class="y">=== 2. Resource providers ===</span>
Registering : Microsoft.Synapse (finishes in the background)        <span class="d">... 11 providers</span>
<span class="y">=== 3. User-assigned managed identity ===</span>
created: id-fintrust-dev-pipelines
<span class="y">=== 4. Key Vault (Azure RBAC permission model) ===</span>
created: kv-fintrust-dev-kn
Name                RbacAuthorization    SoftDeleteDays    PurgeProtection
kv-fintrust-dev-kn  <span class="g">True</span>                 7
<span class="y">=== 5. Role assignments (scope: this Key Vault only) ===</span>
assigned: Key Vault Secrets Officer -> you
assigned: Key Vault Secrets User -> id-fintrust-dev-pipelines
<span class="y">=== 6. Secrets (generated here, never printed, never saved in the repo) ===</span>
  waiting for your Key Vault role to take effect (1/10)...   <span class="r">← 3 normal</span>
created: pg-admin-password (value not shown)
created: sql-admin-password (value not shown)
''', "1 Run the script · 2 Type yes · 3 A few \"waiting\" lines are normal while the new role applies")

IMAGES["07-rg-tags"] = portal(
 "Home › Resource groups › rg-fintrust-dev", "rg-fintrust-dev",
 '''<div class="cols"><div class="nav"><div class="on">Overview</div><div>Access control (IAM)</div><div>Tags</div><div>Cost analysis</div></div>
 <div class="main"><table style="width:auto"><tr><td><b>Location</b></td><td>Central India</td></tr>
 <tr><td><b>Tags</b><span class="m">1</span></td><td class="hl"><span class="tag">project : fintrust</span><span class="tag">env : dev</span><span class="tag">owner : kn</span><span class="tag">costcenter : learning</span><span class="tag">managedBy : cli</span></td></tr></table>
 <h2>Resources <span class="m">2</span></h2>
 <table class="hl"><tr><th>Name</th><th>Type</th><th>Location</th></tr>
 <tr><td>id-fintrust-dev-pipelines</td><td>Managed Identity</td><td>Central India</td></tr>
 <tr><td>kv-fintrust-dev-kn</td><td>Key vault</td><td>Central India</td></tr></table>
 <div class="note">Exactly <b>two</b> resources. The budget isn't here: it belongs to the subscription.</div></div></div>''',
 "1 Five tags · 2 Two resources: the managed identity and the Key Vault")

IMAGES["08-managed-identity"] = portal(
 "Home › rg-fintrust-dev › id-fintrust-dev-pipelines", "id-fintrust-dev-pipelines | Overview",
 '''<div class="cols"><div class="nav"><div class="on">Overview</div><div>Access control (IAM)</div><div class="grp">Settings</div><div>Federated credentials</div><div>Azure role assignments <span class="m">3</span></div></div>
 <div class="main"><table style="width:auto">
 <tr><td><b>Type</b></td><td>User assigned managed identity</td></tr>
 <tr><td><b>Client ID</b><span class="m">1</span></td><td class="hl">xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx</td></tr>
 <tr><td><b>Object (principal) ID</b><span class="m">2</span></td><td class="hl">yyyyyyyy-yyyy-yyyy-yyyy-yyyyyyyyyyyy</td></tr></table>
 <div class="note"><b>Client ID</b>: what code uses to pick this identity (e.g. <code>AZURE_CLIENT_ID</code> in Module 12).<br>
 <b>Object (principal) ID</b>: what role assignments point to.<br>
 There is <b>no password or secret</b> anywhere on this page. That's the point.</div></div></div>''',
 "1 Client ID · 2 Object (principal) ID · 3 Azure role assignments: should list exactly one")

IMAGES["09-kv-access-configuration"] = portal(
 "Home › rg-fintrust-dev › kv-fintrust-dev-kn", "kv-fintrust-dev-kn | Access configuration",
 '''<div class="cols"><div class="nav"><div>Overview</div><div>Access control (IAM)</div><div class="grp">Objects</div><div>Secrets</div><div class="grp">Settings</div><div class="on">Access configuration <span class="m">1</span></div><div>Networking</div><div>Properties</div></div>
 <div class="main"><h2>Permission model</h2>
 <div class="radio hl" style="padding:6px 10px"><span class="dot on"></span><b>Azure role-based access control (recommended)</b><span class="m">2</span></div>
 <div class="radio" style="padding:6px 10px"><span class="dot"></span>Vault access policy</div>
 <h2 style="margin-top:22px">Properties</h2>
 <table style="width:auto"><tr><td>Soft-delete</td><td>Enabled · retention <b>7 days</b></td></tr><tr><td>Purge protection</td><td>Disabled (dev only)</td></tr></table>
 <div class="note">Don't change anything here. Just confirm the model is <b>Azure role-based access control</b>.</div></div></div>''',
 "1 Access configuration · 2 Azure role-based access control is selected")

IMAGES["10-kv-role-assignments"] = portal(
 "Home › kv-fintrust-dev-kn › Access control (IAM) › Role assignments", "kv-fintrust-dev-kn | Access control (IAM)",
 '''<table><tr><th>Name</th><th>Type</th><th>Role</th><th>Scope</th></tr>
 <tr><td>👤 You</td><td>User</td><td class="hl"><b>Key Vault Secrets Officer</b><span class="m">1</span></td><td>This resource</td></tr>
 <tr><td>🔑 id-fintrust-dev-pipelines</td><td>Managed identity</td><td class="hl"><b>Key Vault Secrets User</b><span class="m">2</span></td><td>This resource</td></tr>
 <tr><td>👤 You</td><td>User</td><td>Owner<span class="m">3</span></td><td class="muted">Subscription (inherited)</td></tr></table>
 <div class="note"><b>Officer</b> = create, change, delete and read secrets (you). <b>User</b> = read secret values only (pipelines).<br>
 Your inherited <b>Owner</b> role manages the vault but gives <b>no</b> access to secrets: control plane vs data plane.<br>
 <b>If it fails:</b> if row 1 is missing, click <b>+ Add › Add role assignment › Key Vault Secrets Officer › Members: you › Review + assign</b>.</div>''',
 "1 You: Secrets Officer · 2 Identity: Secrets User · 3 Inherited Owner (control plane only)")

IMAGES["11-kv-secrets"] = portal(
 "Home › kv-fintrust-dev-kn › Secrets", "kv-fintrust-dev-kn | Secrets",
 '''<div><span class="btn2">+ Generate/Import</span> <span class="btn2">⟳ Refresh</span></div>
 <table style="margin-top:12px" class="hl"><tr><th>Name</th><th>Type</th><th>Status</th><th>Expiration date</th></tr>
 <tr><td>pg-admin-password</td><td>password</td><td>✔ Enabled</td><td class="muted">—</td></tr>
 <tr><td>sql-admin-password</td><td>password</td><td>✔ Enabled</td><td class="muted">—</td></tr></table><span class="m">1</span>
 <div class="note">🔒 You <b>could</b> click a secret › current version › <b>Show Secret Value</b>. <b>Don't.</b><br>
 Nobody needs to see these passwords: scripts read them straight from the vault when a server is created.<br>
 Never screenshot, copy or paste a secret value.</div>''',
 "1 Two secrets, both Enabled, content type password")

IMAGES["12-verify-output"] = terminal("Cloud Shell", '''<span class="g">you@Azure</span>:<span class="c">~/banking-saas-data-platform</span>$ bash scripts/azure/02_verify_foundation.sh   <span class="r">← 1</span>
Checking Module 2 foundation in subscription: Your subscription

<span class="g">PASS</span>  resource group rg-fintrust-dev exists
<span class="g">PASS</span>  region is centralindia
<span class="g">PASS</span>  tag project=fintrust                       <span class="d">... and env, owner, costcenter</span>
<span class="g">PASS</span>  1 budget(s) found on the subscription
<span class="g">PASS</span>  provider Microsoft.KeyVault                 <span class="d">... 11 providers</span>
<span class="y">WARN</span>  provider Microsoft.Synapse still registering (re-check in 10 min)
<span class="g">PASS</span>  managed identity id-fintrust-dev-pipelines exists
<span class="g">PASS</span>  key vault uses the Azure RBAC permission model
<span class="g">PASS</span>  you have Key Vault Secrets Officer on the vault
<span class="g">PASS</span>  id-fintrust-dev-pipelines has Key Vault Secrets User on the vault
<span class="g">PASS</span>  id-fintrust-dev-pipelines has exactly 1 role assignment (least privilege)
<span class="g">PASS</span>  secret pg-admin-password exists and is readable (24 characters, value not shown)
<span class="g">PASS</span>  secret sql-admin-password exists and is readable (24 characters, value not shown)

Result: 26 passed, 1 warnings, <span class="g">0 failed</span>   <span class="r">← 2</span>
Module 2 foundation looks good.
''', "1 Run the checks · 2 Goal: 0 failed (a provider WARN is fine and clears by itself)")

IMAGES["13-python-check"] = terminal("PowerShell · banking-saas-data-platform", '''PS C:\\Projects\\banking-saas-data-platform&gt; git pull   <span class="d"># get the Module 2 files</span>
PS C:\\Projects\\banking-saas-data-platform&gt; pip install -r scripts/python/requirements.txt   <span class="r">← 1</span>
Successfully installed azure-identity azure-keyvault-secrets ...
PS C:\\Projects\\banking-saas-data-platform&gt; az login   <span class="r">← 2</span>
PS C:\\Projects\\banking-saas-data-platform&gt; python scripts/python/check_key_vault.py --vault kv-fintrust-dev-kn   <span class="r">← 3</span>
Vault        : kv-fintrust-dev-kn
Secret names : pg-admin-password, sql-admin-password
Read 'pg-admin-password': 24 characters, value not shown
Password rules met: yes
Version      : 3f9c1a2b...  updated 2026-12-01 10:42 UTC
''', "1 Install the two packages · 2 Sign in · 3 Run the check: names and a length, never the value", vs=True)
