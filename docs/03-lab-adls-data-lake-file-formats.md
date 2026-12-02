# Module 3 Lab: ADLS Gen2 Data Lake and File Formats, Step by Step

> **Who is this for?** Complete beginners. Follow the steps in order, one at a time.
> **Time:** about 1.5–2 hours (you can stop after any step and continue later) · **Cost:** a few rupees a month
> **Theory first?** What ADLS Gen2, ACLs, Parquet and Delta are is explained in [Module 3](03-adls-data-lake-file-formats.md). This page is only the hands-on part.
> **Before you start:** Module 2 is done and `02_verify_foundation.sh` shows **0 failed**. Your laptop has the project in `C:\Projects\banking-saas-data-platform`.

## How to read the pictures

The pictures are **simplified illustrations** of the Azure portal, Cloud Shell and VS Code, not real screenshots, so your screen may look a little different. The **names of the menus, buttons and fields are the same**.

| Symbol | Meaning |
|---|---|
| 🔴 **1**, **2**, **3** | Red numbered circles: click or fill in that place, in that order |
| ✅ **Check** | What you should see when the step worked |
| ⚠️ **If it fails** | The most common problem and the fix |

---

## Progress checklist

- [ ] Step 1: Get the latest project in Cloud Shell
- [ ] Step 2: Run the data lake script
- [ ] Step 3: Inspect the storage account
- [ ] Step 4: Browse the containers and tenant folders
- [ ] Step 5: Check who has access (RBAC)
- [ ] Step 6: Give one tenant's reader access with ACLs
- [ ] Step 7: Look at data protection and lifecycle rules
- [ ] Step 8: Run the verification script
- [ ] Step 9: Compare file formats on your laptop
- [ ] Step 10: Look inside a Delta table
- [ ] Step 11: Verify the AI, then report back

---

## Step 1: Get the latest project in Cloud Shell

Open **Cloud Shell** (Bash) from the portal's top bar. Cloud Shell forgets files between sessions, so start every module with:

```bash
cd ~
git clone https://github.com/kaustubhn36/banking-saas-data-platform.git 2>/dev/null || true
cd ~/banking-saas-data-platform && git pull
```

✅ **Check:** your prompt ends in `banking-saas-data-platform`, and `ls scripts/azure` lists `03_storage_lake.sh`.

---

## Step 2: Run the data lake script

Read it first (`less scripts/azure/03_storage_lake.sh`, quit with `q`), then run it:

```bash
bash scripts/azure/03_storage_lake.sh
```

![Run the storage script](images/module-03/01-run-storage-script.png)

1. Type `yes` when asked (🔴 2).
2. The script creates the storage account, soft delete, five containers, the reader identity, two role assignments and the lifecycle policy, then uploads 10 files.
3. A few **"waiting for your storage role"** lines (🔴 3) are **normal**.

✅ **Check:** 10 `uploaded:` lines, and a final table listing 10 files under `ledger/...` and `reference/...`.

⚠️ **If it fails:**

| Message | What to do |
|---|---|
| "The name stfintrustdevkn is taken" | Someone else in the world has it. On your laptop, edit the `STORAGE` line in `scripts/azure/config.sh` to e.g. `STORAGE="${STORAGE:-stfintrustdevkn7}"`, commit and push, then `git pull` in Cloud Shell and re-run |
| "Resource group rg-fintrust-dev not found" | Wrong subscription (`az account show`) or Module 2 not done |
| "Could not upload yet" | Your new role is still applying. Wait 5 minutes and run the same command again |

---

## Step 3: Inspect the storage account

![Storage overview](images/module-03/02-storage-overview.png)

Portal → **Resource groups** → `rg-fintrust-dev` → `stfintrustdevkn` → **Overview** → **Properties** tab.

✅ **Check:**

- **Hierarchical namespace: Enabled** (🔴 1). This is what makes it ADLS Gen2.
- **Replication: LRS** (🔴 2).
- **Allow Blob anonymous access: Disabled** (🔴 3).
- Note the **Data Lake Storage endpoint**, `https://stfintrustdevkn.dfs.core.windows.net/`. Spark will use it as `abfss://<container>@stfintrustdevkn.dfs.core.windows.net/`.

---

## Step 4: Browse the containers and tenant folders

![Containers](images/module-03/03-containers.png)

1. Left menu → **Data storage → Containers**.

   ✅ **Check:** five containers, all **Private** (🔴 1).

![Storage browser](images/module-03/04-storage-browser.png)

2. Left menu → **Storage browser** → **Blob containers** → `landing`.
3. If **Authentication method** says *Access key*, click it and switch to **Microsoft Entra user account** (🔴 1). You want to browse with **your** role, not the account's master key.
4. Click down through `ledger` → `tenant_id=T001` → `year=2026` → `month=01` (🔴 2).

✅ **Check:** one file, `transactions_T001_2026-01.csv` (🔴 3), and three tenant folders under `ledger`.

---

## Step 5: Check who has access (RBAC)

![Storage IAM](images/module-03/05-storage-iam.png)

Storage account → **Access control (IAM)** → **Role assignments** tab.

✅ **Check:**

- **You:** Storage Blob Data **Owner** (🔴 1).
- **id-fintrust-dev-pipelines:** Storage Blob Data **Contributor** (🔴 2).
- **id-fintrust-dev-t001-reader** is **not** listed (🔴 3). That's on purpose: it gets access only through ACLs in the next step.

---

## Step 6: Give one tenant's reader access with ACLs

**The goal:** `id-fintrust-dev-t001-reader` (think: Northwind Bank's auditor) may read **only** Northwind's (T001) ledger files. To reach `landing/ledger/tenant_id=T001/...` it needs:

| Folder | Permission | Meaning |
|---|---|---|
| `landing` (container) | `--x` Execute | May pass through |
| `ledger` | `--x` Execute | May pass through |
| `tenant_id=T001` and everything below | `r-x` Read + Execute, also as **default** | May list and read, including next month's files |
| `tenant_id=T002`, `tenant_id=T003` | nothing | Can't see them |

### 6.1 Execute on `landing` and `ledger` (portal)

![Manage ACL execute](images/module-03/06-acl-execute.png)

1. In **Storage browser** → **Blob containers**, find `landing`. Click its **…** menu → **Manage ACL**.
2. On the **Access permissions** tab, click **+ Add principal** (🔴 1), search `id-fintrust-dev-t001-reader`, select it.
3. Tick **Execute** only (🔴 2), then **Save** (🔴 3).
4. Open the `landing` container, find the `ledger` folder, **…** → **Manage ACL**, and do the same: add the reader with **Execute** only, **Save**.

⚠️ Don't add the reader to `tenant_id=T001` here. The next command does that for the folder **and** everything already inside it, which the portal dialog doesn't.

### 6.2 Read on T001 and everything inside (Cloud Shell)

```bash
cd ~/banking-saas-data-platform          # must be in the project folder (see Step 1 if it's missing)
source scripts/azure/config.sh
READER=$(az identity show -g "$RG" -n "$UAMI_T001_READER" --query principalId -o tsv)
echo "reader=$READER  storage=$STORAGE"  # both must be filled in before you continue
az storage fs access update-recursive --file-system landing --path "ledger/tenant_id=T001" \
  --acl "user:$READER:r-x,default:user:$READER:r-x" --account-name "$STORAGE" --auth-mode login
```

![Recursive ACL](images/module-03/07-acl-recursive.png)

- `user:...:r-x` is the **access** ACL: read now.
- `default:user:...:r-x` is the **default** ACL: copied to new folders and files created later, so next month's file is readable too.
- `update-recursive` applies it to `tenant_id=T001` and every folder and file below it.

⚠️ **If it fails** with `scripts/azure/config.sh: No such file or directory`, then `InvalidApiVersionParameter` and "Please provide storage account name": you're in your home folder (`~`), so `config.sh` didn't load and every name was empty. Run Step 1 again, then these lines.

✅ **Check:** `"directoriesSuccessful": 5`, `"filesSuccessful": 3`, `"failureCount": 0` (🔴 2).

### 6.3 Confirm the isolation (portal)

![ACL check](images/module-03/08-acl-check.png)

Open **Manage ACL** on `tenant_id=T001`, then on `tenant_id=T002`. Look only, don't change anything.

✅ **Check:** on T001 the reader has **Read + Execute** (🔴 1); on T002 it doesn't appear (🔴 2).

> **Thought experiment:** what if you now gave the reader **Storage Blob Data Reader** on the account? RBAC is checked **before** ACLs, so it could read **all** tenants. Tenant-scoped access must not come from an account-wide role. (Don't do it; just answer question 5.)

---

## Step 7: Look at data protection and lifecycle rules

![Protection and lifecycle](images/module-03/09-protection-lifecycle.png)

1. Storage account → **Data management → Data protection**.

   ✅ **Check:** soft delete for blobs and containers, **7 days** (🔴 1).
2. **Data management → Lifecycle management**.

   ✅ **Check:** two rules: `landing-cool-then-delete` and `rejected-delete-after-90-days` (🔴 2). Click one to see its conditions.

---

## Step 8: Run the verification script

```bash
bash scripts/azure/04_verify_storage.sh
```

![Verify output](images/module-03/10-verify-output.png)

✅ **Check:** **0 failed** (🔴 2). The output never shows secrets, so it's safe to paste into your report.

⚠️ **If it fails:** each FAIL line says what to fix. ACL FAILs usually mean step 6.2 wasn't run, or you're in a new Cloud Shell session where `$READER` isn't set: run all three lines of 6.2 again.

---

## Step 9: Compare file formats on your laptop

No Azure needed. In VS Code, open the project and a terminal (**Terminal → New Terminal**):

```powershell
cd C:\Projects\banking-saas-data-platform
git pull
pip install -r scripts/python/requirements.txt
python scripts/python/file_formats_demo.py
```

![Demo output](images/module-03/11-demo-output.png)

The script reads the 9 ledger files and writes them as CSV, JSON Lines, Parquet and Delta into a new `local_lake` folder (Git ignores it).

✅ **Check:** the size table (🔴 3) shows roughly **CSV 100%**, **JSON Lines ~280%**, **Parquet ~24%**, **Delta ~29%**. Exact bytes can differ slightly with library versions.

Read each section of the output and match it to section 4.6–4.8 of the theory:

| Output section | What it shows |
|---|---|
| 1 | CSV has no types; one row claims the wrong tenant |
| 2 | Applying types finds bad amounts and timestamps |
| 3 | Same data, very different sizes |
| 4 | Parquet carries its own schema |
| 5 | Reading 2 columns, or 1 tenant out of 3 |
| 6 | Delta UPDATE, history and time travel |

⚠️ **If it fails:** `ModuleNotFoundError` → run the `pip install` line again. "Run this from the repository root" → `cd` into the project folder first.

---

## Step 10: Look inside a Delta table

![Delta log](images/module-03/12-delta-log.png)

1. In VS Code's Explorer, open `local_lake` → `delta` → `transactions`.
2. Open `_delta_log` (🔴 1). There are two commit files.
3. Open `tenant_id=T001` (🔴 2). There are **two** Parquet files, though T001 is one table partition. Why?
4. Open `00000000000000000001.json` (🔴 3). Find the `"add"` and `"remove"` lines.

✅ **Check:** you can explain in one sentence how Delta "updated one row" (that's question 6).

Also open `local_lake/parquet_partitioned`. Notice the `tenant_id=T00x` folders, the same Hive-style layout as in your Azure `landing` container.

---

## Step 11: Verify the AI, then report back

1. Do **section 10** of the [theory page](03-adls-data-lake-file-formats.md#10-verify-the-ai). Write your list of problems **before** opening the answer.
2. Add an entry to `ai-log.md` (same format as Module 2), then:

   ```powershell
   git add ai-log.md
   git commit -m "Module 3: AI log entry"
   git push
   ```

3. Reply with your answers to **questions 2–8** from [section 11](03-adls-data-lake-file-formats.md#11-practice-assignment), including the last 8 lines of `04_verify_storage.sh` and section 3 of the demo output, then **"Module 3 done"**.

---

## Cost and clean-up

| Resource | Cost |
|---|---|
| Storage account (a few MB, LRS, Hot) | A few rupees a month |
| Operations (uploads, listings) | Fractions of a rupee at this volume |
| Identities, role assignments, ACLs, lifecycle policy | Free |

**Don't delete anything.** Modules 6–11 read from `landing` and write Bronze, Silver and Gold here.
