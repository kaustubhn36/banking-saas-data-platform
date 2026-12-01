# Module 2: Azure Foundations and Security

> **Goal:** build the secure base that every later module stands on: a **resource group**, a **budget**, the **RBAC** model, a **managed identity** and a **Key Vault** holding generated passwords that nobody ever types or sees.
> **Time:** theory 1–1.5 hours · lab 1.5–2 hours · **Cost:** practically ₹0
> **Hands-on part:** [Module 2 Lab](02-lab-azure-foundations-security.md) (step by step, with pictures)
> **Before you start:** Module 1 is done and you have an Azure subscription where you are **Owner**.

---

## 1. What is it?

Before a single row of data moves, a professional data platform answers five questions:

| Question | Azure answer | What we create in this module |
|---|---|---|
| **Where** do the resources live, and how do we delete them all at once? | **Resource group** | `rg-fintrust-dev`, with tags |
| **How much** may we spend, and who gets warned? | **Budget** in Cost Management | `budget-fintrust-monthly` with email alerts |
| **Who** may do **what**, and **where**? | **Microsoft Entra ID** + **Azure RBAC** | Role assignments scoped to the vault only |
| How do services sign in **without a password**? | **Managed identity** | `id-fintrust-dev-pipelines` |
| Where do the few unavoidable secrets live? | **Azure Key Vault** | `kv-fintrust-dev-kn` with 2 generated passwords |

### Words you'll hear in this module

| Term | Plain-English meaning |
|---|---|
| **Subscription** | The billing and access boundary in Azure. Your "account" for resources |
| **Resource group (RG)** | A folder for resources that share a lifecycle. Delete the RG, everything inside goes |
| **Tag** | A label (`key=value`) on a resource, used for cost reports and ownership |
| **Budget** | A spending threshold that sends alerts. It does **not** stop spending |
| **Microsoft Entra ID** | Azure's identity directory (formerly Azure Active Directory) |
| **Security principal** | Anything that can sign in: a user, a group, a service principal or a managed identity |
| **RBAC** | Role-Based Access Control: *who* gets *which role* at *which scope* |
| **Scope** | Where a role applies: management group, subscription, resource group or one resource |
| **Control plane** | Managing a resource (create, configure, delete). Example: creating a Key Vault |
| **Data plane** | Using what's inside a resource. Example: reading a secret, a blob or a table |
| **Managed identity** | An identity Azure creates and rotates for a service. No password to store |
| **Key Vault** | A hardened store for secrets, keys and certificates |
| **Soft delete** | A deleted vault or secret can be recovered for a retention period (7–90 days) |
| **Least privilege** | Give the smallest role, at the smallest scope, for the shortest time |

### ⚠️ Two different meanings of "tenant"

This project uses the word *tenant* in two unrelated ways. Interviewers love this confusion, so get it straight now:

| | **Microsoft Entra tenant** | **SaaS tenant (our customer bank)** |
|---|---|---|
| What it is | Your organisation's **identity directory** in Microsoft's cloud | A **customer bank** using the FinTrust platform |
| Example in this project | The directory your Azure subscription trusts | `T001` Northwind Bank, `T002` Contoso Bank, `T003` Fabrikam Bank |
| How many | **One** (for this project) | **Three** (and growing) |
| Where it shows up | Sign-in, users, managed identities, `az account show` → `tenantId` | The `tenant_id` column in every table, `tenantId` in Cosmos DB |
| Isolation done by | Entra ID and RBAC | Our data design: keys, filters, RLS, per-tenant paths |

When this course says **"tenant"** on its own, it means a **customer bank**. When it means the directory, it says **"Entra tenant"**.

---

## 2. Why do we need it? The business problem

FinTrust Cloud holds data for three banks. Banks are regulated, and every bank's security team will ask FinTrust the same questions before signing a contract:

1. *"Where is our data, and who can reach it?"* → RBAC with documented role assignments.
2. *"Are passwords stored in code or config files?"* → No: managed identities, and Key Vault for the rest.
3. *"Can one of your engineers read our data by accident?"* → Least privilege, data-plane roles only where needed.
4. *"Can you prove who changed what?"* → Everything in Azure is logged (activity log); Key Vault access can be logged too (Module 13).
5. *"What happens if a key leaks?"* → Secrets are rotated in one place, and soft delete protects against mistakes.

And for FinTrust itself: an untracked Spark pool left running over a weekend costs real money. **Budgets** catch that early.

**If you skip this module**, every later module would need passwords in scripts, broad "Owner everywhere" permissions, and luck with the bill: exactly the habits that fail security reviews and interviews.

---

## 3. Real-world example

**Monday, 10:00.** A data engineer at FinTrust needs a new pipeline that loads Contoso Bank's card data from Azure SQL.

**The old way (what goes wrong):**

- They ask a colleague for the SQL password over chat. It's now in chat history forever.
- They paste it into the pipeline's linked service and into a test script. The test script gets committed to Git.
- Six months later the password is rotated. Three pipelines break at 2 a.m. because nobody knew where it was used.
- A security scan finds the password in Git history. Every system that used it must be treated as compromised.

**The FinTrust way (what you build in this module):**

- The SQL admin password was **generated by a script** and written **straight into Key Vault**. No human has ever seen it.
- Pipelines use a **managed identity**. Where a password is unavoidable, the pipeline reads it from Key Vault **at run time**.
- The identity has **Key Vault Secrets User** on **one vault**: it can read secrets, nothing else, nowhere else.
- Rotation means updating **one secret**. Every consumer picks up the new version.
- The engineer's own account can manage secrets in the dev vault but has **no** rights in production.

That difference is the whole of this module.

---

## 4. Concepts in depth

### 4.1 The Azure hierarchy and scope

```mermaid
flowchart TD
    MG["Management group<br/>(optional, for many subscriptions)"] --> SUB["Subscription<br/>billing + access boundary"]
    SUB --> RG["Resource group<br/>rg-fintrust-dev"]
    RG --> KV["Key Vault<br/>kv-fintrust-dev-kn"]
    RG --> ID["Managed identity<br/>id-fintrust-dev-pipelines"]
    RG --> LATER["Storage, Synapse, databases...<br/>(later modules)"]
```

A role assigned at a scope is **inherited by everything below it**. Owner on the subscription means Owner on every resource group and resource inside. That's why we assign roles at the **lowest scope that works**: this module's roles are on the **vault**, not the resource group or subscription.

### 4.2 Resource groups, naming and tags

**One resource group for the whole project** gives you:

- one place to see everything,
- one cost view (Cost Management → filter by resource group),
- one command to clean up at the end: `az group delete --name rg-fintrust-dev`.

In companies you'll usually see one RG per **application + environment** (`rg-fintrust-dev`, `rg-fintrust-test`, `rg-fintrust-prod`), so that dev can be deleted or locked down without touching prod.

**Tags** we put on every resource:

| Tag | Value | Why |
|---|---|---|
| `project` | `fintrust` | Group costs by project |
| `env` | `dev` | Never confuse dev with prod |
| `owner` | `kn` (your initials) | Who to ask before deleting |
| `costcenter` | `learning` | Who pays |
| `managedBy` | `cli` | Created by script, so change it by script |

> Tags on a resource group are **not** inherited automatically by the resources inside. That's why the script tags each resource it creates. (Azure Policy can enforce inheritance; you'll see policy ideas in section 4.9.)

### 4.3 Budgets and cost alerts

A **budget** compares actual (and forecast) cost against an amount and **emails** you at thresholds you choose.

| Setting | Value we use | Why |
|---|---|---|
| Scope | Your subscription | Catches cost anywhere, not just in our RG |
| Reset period | Monthly | Matches the bill |
| Amount | e.g. ₹2,000 (choose what you're comfortable with) | A learning project should cost far less |
| Alerts | **Actual** 50%, 80%, 100% · **Forecasted** 100% | Forecast warns you *before* you overspend |

**Important:** a budget **does not stop** resources. It only warns. Stopping things (pausing Spark, stopping PostgreSQL) is still your job: golden rule 3 from Module 1.

### 4.4 Microsoft Entra ID: who can sign in

Every request to Azure is made by a **security principal**:

| Principal | Example in this project | Has a password? |
|---|---|---|
| **User** | You | Yes (plus MFA) |
| **Group** | e.g. "fintrust-data-engineers" in a company | n/a: members inherit its roles |
| **Service principal** | An app registration for an external tool, or GitHub Actions (Module 14) | Secret/certificate, or **federated credential** (no secret) |
| **Managed identity** | `id-fintrust-dev-pipelines`, the Synapse workspace identity | **No**: Azure handles the credentials |

In companies, roles are given to **groups**, not individual people, so joiners and leavers are handled by group membership.

### 4.5 Azure RBAC: who can do what, where

A **role assignment** has three parts:

```text
   WHO (security principal)  +  WHAT (role definition)  +  WHERE (scope)
   id-fintrust-dev-pipelines     Key Vault Secrets User     kv-fintrust-dev-kn
```

#### Control plane vs data plane: the most important idea in this module

| | Control plane | Data plane |
|---|---|---|
| Meaning | **Manage** the resource | **Use** the data inside it |
| Key Vault example | Create the vault, change its settings | Read or write a **secret** |
| Storage example (Module 3) | Create the storage account | Read or write a **blob** |
| Typical roles | Owner, Contributor, Reader | Key Vault Secrets User/Officer, Storage Blob Data Reader/Contributor |

**Owner is a control-plane role.** As Owner you can create a Key Vault, but with the RBAC model you **cannot read or write its secrets** until you also have a data-plane role. This surprises almost everyone the first time (see Common errors). It's deliberate: the people who manage infrastructure shouldn't automatically see the secrets in it.

#### Built-in roles you'll use in this project

| Role | Plane | Can do | Used for |
|---|---|---|---|
| **Owner** | Control | Everything, **including granting access** | You, on your subscription |
| **Contributor** | Control | Everything **except** granting access | CI/CD deployments (Module 14) |
| **Reader** | Control | View resources only | Auditors, reviewers |
| **User Access Administrator** | Control | Manage role assignments only | Security teams |
| **Key Vault Administrator** | Data | All data actions on secrets, keys, certificates | Rarely needed; too broad for us |
| **Key Vault Secrets Officer** | Data | Create, update, delete, read **secrets** | **You**, on the vault |
| **Key Vault Secrets User** | Data | **Read** secret values only | **Pipelines and apps** |
| **Storage Blob Data Contributor** | Data | Read, write, delete blobs | Pipelines writing to the lake (Module 3) |
| **Storage Blob Data Reader** | Data | Read blobs | Readers of the lake |

#### Rules of thumb

1. **Least privilege:** the smallest role at the smallest scope. Reading secrets? Secrets User, not Officer, not Administrator.
2. **Deny by default:** no role means no access. There's nothing to "turn off".
3. **Roles take a few minutes to apply** after assignment. Waiting and retrying is normal, which is why the script retries.
4. **Prefer identities over people:** pipelines run as managed identities, not as your user.

### 4.6 Managed identities: no passwords at all

A managed identity is an Entra ID identity that **Azure creates, owns and rotates** for a service. The service asks Azure for a short-lived **token**, and uses it to call Key Vault, Storage, SQL and others.

```mermaid
sequenceDiagram
    participant App as Function / Synapse pipeline
    participant IMDS as Azure identity endpoint
    participant Entra as Microsoft Entra ID
    participant KV as Key Vault
    App->>IMDS: I need a token for Key Vault
    IMDS->>Entra: (on behalf of the managed identity)
    Entra-->>App: short-lived access token
    App->>KV: GET secret  (Authorization: Bearer token)
    KV->>KV: Check RBAC: does this identity have Secrets User here?
    KV-->>App: secret value
```

No password appears anywhere in that flow.

| | **System-assigned** | **User-assigned** |
|---|---|---|
| Created | Automatically, as part of one resource (e.g. the Synapse workspace) | Separately, as its own resource |
| Lifecycle | Deleted with that resource | Lives until **you** delete it |
| Shared by | Exactly one resource | One **or many** resources |
| Roles granted | After the resource exists | **Before** the resources exist: good for planned, repeatable setups |
| In this project | Synapse workspace identity (Module 6) | `id-fintrust-dev-pipelines` (this module), attached to the Function app (Module 12) and usable as a Synapse credential |

**DefaultAzureCredential** (Python, .NET, Java, JavaScript SDKs) tries several sign-in methods in order: environment variables, managed identity, Azure CLI login and more. The same code therefore uses **your `az login`** on your laptop and the **managed identity** inside Azure. You'll see it in `scripts/python/check_key_vault.py`.

### 4.7 Azure Key Vault

| Object | What it holds | Example |
|---|---|---|
| **Secret** | Any small sensitive string | Database admin password, third-party API key |
| **Key** | Cryptographic key (never leaves the vault) | Customer-managed encryption key |
| **Certificate** | X.509 certificate with private key | TLS certificate |

#### Permission model: Azure RBAC, not access policies

Key Vault has two permission models:

| | **Azure RBAC** (we use this) | **Vault access policies** (legacy) |
|---|---|---|
| Managed in | Same place as every other Azure permission (IAM) | A separate list inside each vault |
| Scope | Vault, **or a single secret** | Whole vault only |
| Audit and review | Same tools as all role assignments | Separate |
| Default for **new** vaults | Yes, from Key Vault control-plane API version **2026-02-01** and in the portal | Must be chosen explicitly |

Our script still sets `--enable-rbac-authorization true` explicitly, so the result doesn't depend on which CLI version you have. Existing vaults keep whatever model they were created with until someone changes it.

#### Soft delete and purge protection

- **Soft delete** is always on. A deleted vault (or secret) is kept for the **retention period** (we use the minimum, 7 days) and can be recovered. During that time **the vault name stays reserved**, so re-creating a vault with the same name fails until you recover or **purge** it.
- **Purge protection** forbids purging before the retention period ends, even for Owners. Production vaults should turn it on. We leave it **off** in dev so you can clean up and re-run freely. (Once turned on, it can't be turned off.)

#### Secrets in this module

| Secret name | Used in | Why it exists |
|---|---|---|
| `pg-admin-password` | Module 4: PostgreSQL server admin | A server needs an admin password at creation |
| `sql-admin-password` | Module 5: Azure SQL server admin | Same; day-to-day access will use Entra identities |

Both are **generated by the script**, written straight into the vault, and **never printed**. Later modules read them into a shell variable at the moment they're needed.

#### Network (for awareness)

In production a vault usually has **public network access disabled** and is reached through a **private endpoint**. For learning we keep public access with RBAC as the gate. Module 13 discusses the production setup.

### 4.8 Multi-tenant secrets: how a SaaS company organises them

Sometimes a **customer bank** brings its own secret: an SFTP password for its file drop, an API key for its payment gateway. Two common designs:

| Design | How | Good | Watch out |
|---|---|---|---|
| **Shared vault, per-tenant names** | `t001-sftp-password`, `t002-sftp-password` in one vault; RBAC assigned **per secret** | Simple, cheap, one place to monitor | Naming discipline; one vault's throughput limits are shared |
| **Vault per tenant** | `kv-fintrust-t001`, `kv-fintrust-t002`... | Strongest isolation; a tenant's vault can be deleted when they leave | More resources to manage and monitor |

Large SaaS platforms often start with the first and move big or regulated tenants to the second. Because Key Vault RBAC can be scoped to **one secret**, a tenant-specific process can be given access to **only that tenant's secret**: tenant isolation in the identity layer, not just in the data.

### 4.9 Guardrails beyond this module (awareness)

| Feature | What it does | Example |
|---|---|---|
| **Azure Policy** | Enforces or audits rules on resources | Allowed regions; require the `owner` tag; deny public network access |
| **Resource lock** | `CanNotDelete` or `ReadOnly` on a resource | Lock the prod Key Vault against deletion |
| **Privileged Identity Management (PIM)** | Just-in-time elevation to powerful roles | Engineers become Owner for 1 hour, with approval |
| **Activity log** | Every control-plane action, who and when | "Who deleted that storage account?" |

### 4.10 The project's RBAC plan

This is the target access design for the whole platform. You build the first two rows now; later modules add the rest. Keep this table: it's a great thing to walk an interviewer through.

| Principal | Role | Scope | Module | Why |
|---|---|---|---|---|
| You | Owner | Subscription | (given) | Learning setup: you build everything |
| You | **Key Vault Secrets Officer** | Key Vault | **2** | Create and rotate secrets |
| `id-fintrust-dev-pipelines` | **Key Vault Secrets User** | Key Vault | **2** | Pipelines and functions read secrets at run time |
| You | Storage Blob Data Contributor | Storage account | 3 | Upload and inspect lake files |
| `id-fintrust-dev-pipelines` | Storage Blob Data Contributor | Storage account | 3 | Write landing/bronze files |
| Synapse workspace identity | Storage Blob Data Contributor | Storage account | 6 | Spark and pipelines read and write the lake |
| Synapse workspace identity | Key Vault Secrets User | Key Vault | 6 | Linked services read secrets |
| `id-fintrust-dev-pipelines` | Cosmos DB data-plane role | Cosmos DB account | 12 | The Function writes payment events |
| GitHub Actions (federated identity) | Contributor | Resource group | 14 | CI/CD deploys without a stored secret |

Notice: **nothing except you has a role at subscription scope**, and every service identity has only the data-plane roles it needs.

---

## 5. Portal steps (summary)

The [lab](02-lab-azure-foundations-security.md) walks through each one with pictures:

1. Confirm you're **Owner** of the subscription.
2. **Create the budget first** (Cost Management → Budgets).
3. Open **Cloud Shell** (Bash).
4. Clone the repository and check `scripts/azure/config.sh`.
5. Run `01_foundation.sh`.
6. Inspect the result in the portal: tags, managed identity, Key Vault permission model, role assignments, secret list.
7. Run `02_verify_foundation.sh`.
8. Read a secret from your laptop with Python, **without printing it**.
9. Do the "Verify the AI" exercise and start your `ai-log.md`.

---

## 6. Practical implementation

### 6.1 What gets built

```mermaid
flowchart LR
    subgraph SUB["Your subscription"]
        BUD["Budget<br/>budget-fintrust-monthly"]
        subgraph RG["rg-fintrust-dev (tagged)"]
            ID["Managed identity<br/>id-fintrust-dev-pipelines"]
            subgraph KV["Key Vault kv-fintrust-dev-kn (RBAC)"]
                S1["pg-admin-password"]
                S2["sql-admin-password"]
            end
        end
    end
    YOU["You"] -- "Key Vault Secrets Officer" --> KV
    ID -- "Key Vault Secrets User" --> KV
```

### 6.2 The scripts

| File | What it does |
|---|---|
| [`scripts/azure/config.sh`](../scripts/azure/config.sh) | **Every** Azure name in the project, in one place. Names only, never secrets |
| [`scripts/azure/01_foundation.sh`](../scripts/azure/01_foundation.sh) | Creates the RG, registers providers, creates the identity and vault, assigns roles, generates secrets. Safe to re-run |
| [`scripts/azure/02_verify_foundation.sh`](../scripts/azure/02_verify_foundation.sh) | Read-only checks with PASS / WARN / FAIL. Output is safe to share |
| [`scripts/python/check_key_vault.py`](../scripts/python/check_key_vault.py) | Reads a secret the way an application does, with `DefaultAzureCredential`, and never prints it |
| [`ai-log.md`](../ai-log.md) | Your prompt log, with a worked example |

The budget is created in the **portal**, because budget alert settings are clearest there and you'll do it before anything else exists.

---

## 7. Explanation: the important lines

**One config file for all names.**

```bash
source "$(dirname "$0")/config.sh"
```

Every script loads the same names. You never retype `stfintrustdevkn` in a terminal, so a typo can't create a second, accidental resource.

**Idempotent ("safe to re-run") steps.**

```bash
if [ "$(az group exists --name "$RG")" = "true" ]; then echo "exists"; else az group create ...; fi
```

Each step checks before creating. Re-running after a failure continues where it stopped. Idempotency is a core data-engineering habit too (Module 8): a pipeline re-run must not duplicate data.

**Register providers early.**

```bash
az provider register --namespace Microsoft.Synapse
```

A new subscription must register a service's provider before it can create that type of resource. Doing all of them now prevents `MissingSubscriptionRegistration` errors in later modules.

**Key Vault with RBAC and short retention.**

```bash
az keyvault create --name "$KV" ... --enable-rbac-authorization true --retention-days 7
```

**Roles at the vault scope, by object ID.**

```bash
az role assignment create --assignee-object-id "$UAMI_PRINCIPAL_ID" \
  --assignee-principal-type ServicePrincipal \
  --role "Key Vault Secrets User" --scope "$KV_ID"
```

`--scope "$KV_ID"` (the vault's full resource ID) keeps the role on one resource. Giving the object ID and principal type directly avoids a directory lookup that can fail for a few seconds after a new identity is created.

**Secrets nobody sees.**

```bash
generate_password > "$tmp"          # Python's secrets module: cryptographically random
az keyvault secret set --vault-name "$KV" --name "$name" --file "$tmp" ...
rm -f "$tmp"
```

The value never goes on the command line (where it would appear in shell history and the process list) and is never echoed. Existing secrets are **never overwritten**, because a later module's server will be using them.

**Reading a secret without exposing it.**

```bash
az keyvault secret show --vault-name "$KV" --name pg-admin-password --query "length(value)" -o tsv
```

Proves you can read it while printing only its length. In later modules you'll read the value straight into a variable that is never echoed:

```bash
PG_ADMIN_PASSWORD=$(az keyvault secret show --vault-name "$KV" --name pg-admin-password --query value -o tsv)
```

---

## 8. Expected output

After the lab:

- [ ] A budget on your subscription with alerts at 50%, 80%, 100% (actual) and 100% (forecast).
- [ ] `rg-fintrust-dev` in your region, tagged `project`, `env`, `owner`, `costcenter`, `managedBy`.
- [ ] `id-fintrust-dev-pipelines` (user-assigned managed identity) in the RG.
- [ ] `kv-fintrust-dev-kn` with **Permission model: Azure role-based access control**.
- [ ] Two role assignments on the vault: you → Secrets Officer, the identity → Secrets User.
- [ ] Two secrets, `pg-admin-password` and `sql-admin-password`, whose values you have **never seen**.
- [ ] `02_verify_foundation.sh` ends with **0 failed**.
- [ ] `check_key_vault.py` on your laptop prints the secret names and a length, not a value.
- [ ] `ai-log.md` has your first real entry.

---

## 9. Common errors

| Error / symptom | Cause | Fix |
|---|---|---|
| `AuthorizationFailed` when creating the RG | You're not Owner/Contributor on this subscription, or the wrong subscription is selected | `az account show`; switch with `az account set --subscription "<name>"` |
| `MissingSubscriptionRegistration` | Resource provider not registered yet | Run the script again; it registers providers. Registration can take a few minutes |
| `VaultAlreadyExists` / name not available | Key Vault names are **globally unique** | Change `INITIALS` in `config.sh` (e.g. `kn7`) and re-run |
| Script stops: "A soft-deleted vault called ... exists" | You deleted the vault earlier; the name is reserved for the retention period | `az keyvault recover --name <vault>` to get it back, or `az keyvault purge --name <vault>` to free the name |
| `Forbidden` … `does not have secrets get/set permission` … even though you're **Owner** | Owner is control plane only; secrets are data plane | Assign yourself **Key Vault Secrets Officer** on the vault (the script does), then wait a few minutes |
| Script prints "waiting for your Key Vault role to take effect" several times | Role assignments take a few minutes to apply | Normal. If it gives up, wait 5 minutes and re-run; finished steps are skipped |
| `az ad signed-in-user show` fails | Some account types can't read their own directory object from Cloud Shell | Assign **Key Vault Secrets Officer** to yourself in the portal (lab step 6, "If it fails"), then re-run |
| `PrincipalNotFound` when assigning a role to a new identity | Directory replication delay | The script passes `--assignee-object-id` and `--assignee-principal-type` to avoid this; otherwise wait a minute and retry |
| Can't create a budget, or Budgets is greyed out | Some subscription offers don't support budgets, or you're not Owner/Contributor on the billing scope | Use the subscription's spending limit or cost alerts if available; at minimum check **Cost analysis** every study session |
| Budget alert email never arrives | Alerts are evaluated a few times a day, and cost data lags by up to a day | Normal. Check the alert recipients and spam folder |
| `DefaultAzureCredential failed to retrieve a token` (Python) | Not signed in on the laptop | `az login` (or `az login --use-device-code`), then re-run |
| Python `403 Forbidden` | Signed in as a different account, or role not applied yet | `az account show` should show the same user as in the portal; wait a few minutes |

---

## 10. Verify the AI

An engineer asked an AI assistant: *"Write an Azure CLI script that creates a Key Vault, gives our pipeline's managed identity access, and stores the PostgreSQL admin password."* This came back:

```bash
SUB=$(az account show --query id -o tsv)
az keyvault create -n kv-fintrust-dev-kn -g rg-fintrust-dev --enable-rbac-authorization false
az keyvault set-policy -n kv-fintrust-dev-kn --object-id $MI_ID \
  --secret-permissions get list set delete purge
az role assignment create --assignee $MI_ID --role Owner --scope /subscriptions/$SUB
az keyvault secret set --vault-name kv-fintrust-dev-kn -n pg-admin-password --value "Fintrust@2026"
echo "PostgreSQL password is: $(az keyvault secret show --vault-name kv-fintrust-dev-kn -n pg-admin-password --query value -o tsv)"
```

It runs without errors. **Find at least six problems** before reading on, then compare with `01_foundation.sh`.

<details>
<summary>Answer (open after trying)</summary>

| # | Problem | Why it matters | Better |
|---|---|---|---|
| 1 | `--enable-rbac-authorization false` | Legacy access policies: separate, whole-vault permissions, harder to audit | Azure RBAC |
| 2 | `set-policy ... set delete purge` | A pipeline only needs to **read**. It could delete or purge secrets | Key Vault Secrets User |
| 3 | `--role Owner --scope /subscriptions/$SUB` | The pipeline identity can now do **anything** in the subscription, including granting itself more access | No subscription role at all; data-plane role on the vault only |
| 4 | Password typed in the script | It's in Git, shell history and the AI chat. It's weak and guessable too | Generate it randomly; write it via `--file` |
| 5 | `--value "..."` on the command line | Visible in the process list and history | `--file` from a private temp file |
| 6 | `echo` prints the password | Ends up in terminal scroll-back, logs, screenshots and CI output | Print the length, never the value |
| 7 | No checks before creating | Re-running changes or breaks things | Idempotent "exists?" checks |
| 8 | `$MI_ID` is never defined | It's a hallucinated/missing variable; with an empty value some commands fail or behave unexpectedly | Look the ID up: `az identity show ... --query principalId` |

</details>

Record this exercise in your `ai-log.md` (the file contains a worked example of the format).

---

## 11. Practice assignment

**A. Build** (follow the [lab](02-lab-azure-foundations-security.md))

1. Create the budget, run `01_foundation.sh`, then `02_verify_foundation.sh`.

**B. Understand**

2. You're **Owner** of the subscription. Why couldn't you read a secret until you had **Key Vault Secrets Officer**? Answer using the words *control plane* and *data plane*.
3. Which role does `id-fintrust-dev-pipelines` have, at what **scope**? Why not Owner on the resource group?
4. Explain the difference between the **Entra tenant** and a **SaaS tenant** in this project, with one example of each.
5. You delete the Key Vault by mistake and immediately run `01_foundation.sh` again. What happens, and what are your two options?
6. Why does `01_foundation.sh` never overwrite an existing secret?

**C. Verify the AI**

7. Do section 10. List the problems you found **before** opening the answer, and add the entry to `ai-log.md`.

**D. Prove it**

8. Paste the **last 10 lines** of `02_verify_foundation.sh` output, and the output of `check_key_vault.py`. (Both are safe: no secret values.)

When finished, reply with your answers to **2–8** and **"Module 2 done"**.

---

## 12. Interview questions

1. **What's the difference between Azure RBAC control-plane and data-plane roles? Give an example.**
   Control-plane roles manage resources (Owner, Contributor); data-plane roles use the data inside (Key Vault Secrets User, Storage Blob Data Reader). An Owner can create a Key Vault but can't read its secrets without a data-plane role, by design.

2. **System-assigned vs user-assigned managed identity: when would you use each?**
   System-assigned is tied to one resource and deleted with it: simplest when one service needs access. User-assigned is a standalone resource shared by several services and can be granted roles before those services exist: good for repeatable deployments, blue/green swaps, or many functions sharing the same access.

3. **How do you keep secrets out of a data platform's code and pipelines?**
   Prefer managed identities so most connections need no secret at all. Put unavoidable secrets in Key Vault, referenced by linked services or read at run time. Never commit them, never print them, scan repos for leaks, rotate from one place.

4. **Key Vault RBAC vs access policies?**
   RBAC uses standard Azure role assignments, can be scoped down to a single secret, and is managed and audited like all other access. Access policies are a legacy, per-vault list. RBAC is the default for new vaults (API 2026-02-01 onwards) and the recommended model.

5. **What's least privilege, and how did you apply it?**
   The minimum role at the minimum scope. The pipeline identity got Secrets User (read-only) on one vault, not Owner on the subscription; my own account got Secrets Officer, not Key Vault Administrator.

6. **What are soft delete and purge protection?**
   Soft delete keeps deleted vaults and secrets recoverable for a retention period. Purge protection prevents permanent deletion until that period ends, even by admins. Production should enable purge protection; dev often leaves it off so names can be reused.

7. **How would you store per-customer secrets in a multi-tenant SaaS?**
   Either one shared vault with per-tenant secret names and per-secret RBAC, or a vault per tenant for stronger isolation. Choose by isolation requirements, number of tenants and throughput limits.

8. **A budget alert fired at 80% mid-month. What do you do?**
   Open Cost analysis grouped by resource, find the driver (often a running Spark or SQL pool), stop or scale it down, and add a guardrail (auto-pause, schedule, policy). Remember budgets alert but don't stop spending.

9. **Why should resources be tagged, and what tags do you use?**
   Tags drive cost reports, ownership and automation: project, environment, owner, cost centre, managed-by. Without them, nobody knows who can delete a forgotten resource.

10. **What is DefaultAzureCredential?**
    A credential chain in the Azure SDKs that tries environment variables, managed identity, developer sign-ins such as the Azure CLI, and others. The same code works locally with `az login` and in Azure with a managed identity, with no secrets in code.

---

➡️ Next: **Module 3: ADLS Gen2 data lake and file formats** (storage account, containers per layer, tenant-partitioned folders, CSV vs JSON vs Parquet vs Delta)
