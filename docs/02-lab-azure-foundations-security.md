# Module 2 Lab: Azure Foundations and Security, Step by Step

> **Who is this for?** Complete beginners. Follow the steps in order, one at a time.
> **Time:** about 1.5–2 hours (you can stop after any step and continue later) · **Cost:** practically ₹0
> **Theory first?** What RBAC, managed identities and Key Vault are is explained in [Module 2](02-azure-foundations-security.md). This page is only the hands-on part.
> **Before you start:** you have an Azure subscription where you are **Owner**, and you can sign in to the [Azure portal](https://portal.azure.com).

## How to read the pictures

The pictures are **simplified illustrations** of the Azure portal and terminals, not real screenshots, so your screen may look a little different. The **names of the menus, buttons and fields are the same**. IDs and email addresses in the pictures are placeholders.

| Symbol | Meaning |
|---|---|
| 🔴 **1**, **2**, **3** | Red numbered circles: click or fill in that place, in that order |
| ✅ **Check** | What you should see when the step worked |
| ⚠️ **If it fails** | The most common problem and the fix |
| 🔒 **Secret** | Never screenshot, paste into chat, or commit this value |

> 🔒 **The rule for this whole module:** you will create two passwords and **never look at them**. If at any point you see a password on your screen, something has gone wrong: stop and re-read the step.

---

## Progress checklist

- [ ] Step 1: Confirm you're Owner of the subscription
- [ ] Step 2: Create the budget (before anything else)
- [ ] Step 3: Open Cloud Shell
- [ ] Step 4: Get the project and check the names
- [ ] Step 5: Run the foundation script
- [ ] Step 6: Inspect what was created in the portal
- [ ] Step 7: Run the verification script
- [ ] Step 8: Read a secret from your laptop, without seeing it
- [ ] Step 9: Verify the AI and start your prompt log
- [ ] Step 10: Answer the questions and report back

---

## Step 1: Confirm you're Owner of the subscription

![View my access](images/module-02/01-view-my-access.png)

1. In the portal's top search bar, type **Subscriptions** and open it. Click **your subscription**.
2. In the left menu, click **Access control (IAM)** (🔴 1).
3. Click **View my access** (🔴 2).

✅ **Check:** your role is **Owner** (🔴 3).

⚠️ **If it fails:** if you're only *Contributor* or *Reader*, you can't assign roles. Ask the subscription's owner to make you Owner, or use a subscription you own.

---

## Step 2: Create the budget (before anything else)

Golden rule 2 from Module 1: **budget alert first**.

![Create budget](images/module-02/02-budget-create.png)

1. Search **Cost Management** → open it → left menu **Budgets** → **+ Add**.
2. **Scope** (🔴 1): your **subscription**. The portal often opens Budgets at your **billing account** instead (the page title then says *Billing account*). Click **Scope** / *Change scope* and pick the **subscription** before clicking **+ Add**, otherwise the verify script in Step 7 can't see the budget.
3. **Name** (🔴 2): `budget-fintrust-monthly`
4. **Reset period:** Monthly. Keep the creation date; set the expiration about two years ahead.
5. **Amount** (🔴 3): a monthly amount you'd be unhappy to exceed, **in your billing currency**. Check the currency the portal shows: `2000` means ₹2,000 on an INR account but **$2,000** on a USD account. On a USD account use something like `25`.
6. Click **Next** (🔴 4).

![Budget alerts](images/module-02/03-budget-alerts.png)

7. Add four **alert conditions** (🔴 1):

   | Type | % of budget |
   |---|---|
   | Actual | 50 |
   | Actual | 80 |
   | Actual | 100 |
   | Forecasted | 100 |

8. **Alert recipients** (🔴 2): your email address.
9. Click **Create** (🔴 3).

✅ **Check:** **Budgets** lists `budget-fintrust-monthly` with your amount.

⚠️ **If it fails:** some subscription offers don't support budgets. If **Budgets** is missing or greyed out, note it in your report and instead open **Cost Management → Cost analysis** at the start of every study session.

> A budget **warns** you; it never stops or deletes anything. Stopping resources is still your job.

---

## Step 3: Open Cloud Shell

Cloud Shell is a Linux terminal in your browser with the Azure CLI already signed in as you.

![Cloud Shell](images/module-02/04-cloud-shell-start.png)

1. Click the **Cloud Shell** icon `>_` in the portal's top bar.
2. If asked, choose **Bash**.
3. On **Getting started**, choose **No storage account required** (🔴 1), pick your subscription (🔴 2), click **Apply** (🔴 3).

✅ **Check:** a prompt like `you@Azure:~$` appears.

> Without storage, files you create in Cloud Shell disappear when the session ends. That's fine: everything we need is in GitHub, and you can clone it again any time.

---

## Step 4: Get the project and check the names

![Clone and config](images/module-02/05-clone-and-config.png)

Type these commands one at a time (or paste them with **Ctrl+Shift+V** / right-click → Paste):

```bash
git clone https://github.com/kaustubhn36/banking-saas-data-platform.git
cd banking-saas-data-platform
grep -E '^(INITIALS|LOCATION|RG|KV|UAMI)=' scripts/azure/config.sh
az account show --query "{subscription:name, user:user.name}" -o table
```

1. The clone (🔴 1) downloads the project.
2. The `grep` (🔴 2) shows the names the scripts will use. **Every** Azure name lives in `scripts/azure/config.sh`, so you never type a resource name by hand.
3. `az account show` (🔴 3) must show **the subscription you want to use**.

⚠️ **If it fails:** wrong subscription? Run `az account list -o table`, then `az account set --subscription "<name>"`.

> **Different initials or region?** Don't edit any other file. Either edit the two lines in `config.sh` (`nano scripts/azure/config.sh`, save with **Ctrl+O**, **Enter**, exit with **Ctrl+X**) or put them in front of the command, e.g. `INITIALS=kn7 bash scripts/azure/01_foundation.sh`. If you choose the second way, use it for **every** script.

---

## Step 5: Run the foundation script

Read the script once before running it. Running code you haven't read is a habit to avoid, even when the code comes from a course or an AI:

```bash
less scripts/azure/01_foundation.sh     # scroll with arrows, quit with q
```

Then run it:

```bash
bash scripts/azure/01_foundation.sh
```

![Run the foundation script](images/module-02/06-run-foundation.png)

1. The script shows your subscription and the names, and asks for confirmation (🔴 1).
2. Type `yes` and press **Enter** (🔴 2).
3. It creates the resource group, registers providers, creates the managed identity and the Key Vault, assigns the two roles, and generates the two passwords.
4. A few **"waiting for your Key Vault role to take effect"** lines (🔴 3) are **normal**: a new role takes a few minutes to apply.

✅ **Check:** the last section lists two secret **names**, `pg-admin-password` and `sql-admin-password`, and **no values**.

⚠️ **If it fails:**

| Message | What to do |
|---|---|
| `VaultAlreadyExists` or "name not available" | Someone else in the world has that vault name. Use different initials, e.g. `INITIALS=kn7`, and re-run |
| "A soft-deleted vault called ... exists" | Your own earlier vault is still in soft delete. Run the `recover` or `purge` command the script prints, then re-run |
| "Could not write ... yet" | The role is still applying. Wait 5 minutes and run the same command again: finished steps are skipped |
| `az ad signed-in-user show` error | Do Step 6.4's "If it fails" (add the role in the portal), then re-run |

The script is **safe to re-run**: it checks before creating anything, and never replaces an existing secret.

---

## Step 6: Inspect what was created in the portal

Seeing the result in the portal is how you learn what the commands did.

### 6.1 The resource group and its tags

![Resource group](images/module-02/07-rg-tags.png)

Search **Resource groups** → `rg-fintrust-dev`.

✅ **Check:** five tags (🔴 1) and exactly two resources (🔴 2): `id-fintrust-dev-pipelines` and `kv-fintrust-dev-kn`.

### 6.2 The managed identity

![Managed identity](images/module-02/08-managed-identity.png)

Click `id-fintrust-dev-pipelines`.

1. Find the **Client ID** (🔴 1) and the **Object (principal) ID** (🔴 2).
2. Click **Azure role assignments** (🔴 3).

✅ **Check:** exactly **one** role assignment: *Key Vault Secrets User* on the vault. And there's **no password anywhere** on the identity: that's what "managed" means.

### 6.3 The Key Vault's permission model

![Access configuration](images/module-02/09-kv-access-configuration.png)

Open `kv-fintrust-dev-kn` → **Settings → Access configuration** (🔴 1).

✅ **Check:** **Azure role-based access control** is selected (🔴 2). Soft delete is on with **7 days** retention. Don't change anything.

### 6.4 Who can do what on the vault

![Role assignments](images/module-02/10-kv-role-assignments.png)

In the vault, click **Access control (IAM)** → **Role assignments** tab.

✅ **Check:**

- **You:** *Key Vault Secrets Officer*, scope *This resource* (🔴 1).
- **id-fintrust-dev-pipelines:** *Key Vault Secrets User*, scope *This resource* (🔴 2).
- **You:** *Owner*, inherited from the subscription (🔴 3). This is the **control-plane** role: it lets you manage the vault, but **not** read its secrets.

⚠️ **If it fails:** if your *Secrets Officer* row is missing (for example because `az ad signed-in-user show` failed), click **+ Add → Add role assignment** → search **Key Vault Secrets Officer** → **Next** → **+ Select members** → choose yourself → **Review + assign**. Wait 5 minutes, then run Step 5 again.

### 6.5 The secrets (look, don't touch)

![Secrets](images/module-02/11-kv-secrets.png)

In the vault, click **Objects → Secrets**.

✅ **Check:** `pg-admin-password` and `sql-admin-password`, both **Enabled** (🔴 1).

🔒 The portal would let you click a secret → its version → **Show Secret Value**. **Don't.** Nobody needs to see these passwords: later modules read them straight from the vault when they create the servers.

---

## Step 7: Run the verification script

Back in Cloud Shell:

```bash
bash scripts/azure/02_verify_foundation.sh
```

![Verify output](images/module-02/12-verify-output.png)

✅ **Check:** the last line says **0 failed** (🔴 2). A **WARN** for a provider that's still registering is fine; it clears by itself within minutes.

This script only **reads**. It never prints a secret value, so its output is safe to paste into your report.

⚠️ **If it fails:** each FAIL line says what's missing. Fix it (usually by waiting a few minutes, or re-running Step 5), then run this script again.

⚠️ **`No such file or directory`?** Cloud Shell without storage is **ephemeral**: when it restarts or times out (about 20 minutes idle), the cloned project is gone and you're back in your home folder (`~`). Nothing in Azure is lost. Just get the project again, then re-run the check:

```bash
cd ~
git clone https://github.com/kaustubhn36/banking-saas-data-platform.git 2>/dev/null || true
cd ~/banking-saas-data-platform && git pull
bash scripts/azure/02_verify_foundation.sh
```

The prompt should end in `banking-saas-data-platform`, not `~`, before you run any `scripts/...` command.

⚠️ **Yellow message "not registered to Microsoft.CloudShell Namespace"?** It's a warning, not an error. Fix it once with `az provider register --namespace Microsoft.CloudShell` (registration finishes in the background).

### Mini-experiment: read a secret without seeing it

```bash
source scripts/azure/config.sh
az keyvault secret show --vault-name "$KV" --name pg-admin-password --query "length(value)" -o tsv
```

✅ **Check:** a number such as `24`. You've proved you can read the secret while printing only its **length**. That's how you'll check secrets from now on.

---

## Step 8: Read a secret from your laptop, without seeing it

This shows how a real application uses Key Vault: **no password in the code**, only an identity.

On your laptop, open the project folder in VS Code and a terminal (**Terminal → New Terminal**).

- If you cloned the project with Git, run `git pull` to get the Module 2 files.
- If you downloaded a zip earlier, clone it instead: `git clone https://github.com/kaustubhn36/banking-saas-data-platform.git`

Then:

```powershell
pip install -r scripts/python/requirements.txt
az login
python scripts/python/check_key_vault.py --vault kv-fintrust-dev-kn
```

![Python check](images/module-02/13-python-check.png)

1. Install the two Azure packages (🔴 1).
2. Sign in (🔴 2). A browser window opens; use the **same account** as the portal. (No browser? Use `az login --use-device-code`.)
3. Run the check (🔴 3).

✅ **Check:** the secret **names**, `24 characters, value not shown`, and `Password rules met: yes`.

**Why this matters:** open `check_key_vault.py` and search for a password or key. There isn't one. `DefaultAzureCredential` used your `az login` here; inside Azure, the same code would use the **managed identity** instead.

⚠️ **If it fails:**

| Message | Fix |
|---|---|
| `No Azure sign-in found` | Run `az login` again |
| `403 Forbidden` | You're signed in as a different account (check `az account show`), or the role hasn't applied yet |
| `az` not recognised | Install the Azure CLI (Module 1, section 7.2) and open a new terminal |

---

## Step 9: Verify the AI and start your prompt log

1. Do the **Verify the AI** exercise in [section 10 of the theory page](02-azure-foundations-security.md#10-verify-the-ai). Write down the problems you find **before** opening the answer.
2. Open `ai-log.md` (in the project's root folder). Read the example entry, then add **your** entry for this exercise under *My entries*.
3. Optional: ask an AI assistant your own question, for example *"Write Azure CLI to give a managed identity access to a Key Vault"*, and check its answer against the verification checklist in Module 1, section 6. Log that too.

> 🔒 Never paste a real secret, subscription ID or email address into an AI prompt or into `ai-log.md`.

If you keep the project in your own Git copy, commit `ai-log.md` now:

```bash
git add ai-log.md
git commit -m "Module 2: first AI log entries"
```

---

## Step 10: Answer the questions and report back

Answer questions **2–8** from [section 11 of the theory page](02-azure-foundations-security.md#11-practice-assignment), including:

- the **last 10 lines** of `02_verify_foundation.sh` output, and
- the output of `check_key_vault.py`.

Both are safe to share: they contain no secret values. Then reply **"Module 2 done"**.

---

## Cost and clean-up

| Resource | Cost |
|---|---|
| Resource group, budget, tags, role assignments | Free |
| User-assigned managed identity | Free |
| Key Vault (Standard) | A tiny charge per 10,000 operations: effectively ₹0 for this project |

**Don't delete anything:** every later module uses this vault and identity. At the end of the course, one command removes everything:

```bash
az group delete --name rg-fintrust-dev
```

Because of soft delete, the vault name then stays reserved for 7 days unless you also run `az keyvault purge --name kv-fintrust-dev-kn`.
