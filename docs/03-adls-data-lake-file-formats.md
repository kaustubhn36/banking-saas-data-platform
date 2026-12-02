# Module 3: ADLS Gen2 Data Lake and File Formats

> **Goal:** build the data lake every later module reads from and writes to: an **ADLS Gen2** storage account with one container per layer, **tenant-partitioned folders**, identity-based access (**RBAC + ACLs**), data protection and a lifecycle policy. Then understand **why** the lake stores data as **Parquet and Delta** rather than CSV, by converting the ledger files yourself.
> **Time:** theory 1.5–2 hours · lab 1.5–2 hours · **Cost:** a few rupees a month
> **Hands-on part:** [Module 3 Lab](03-lab-adls-data-lake-file-formats.md) (step by step, with pictures)
> **Before you start:** Module 2 is done: `rg-fintrust-dev`, `kv-fintrust-dev-kn` and `id-fintrust-dev-pipelines` exist, and `02_verify_foundation.sh` shows 0 failed.

---

## 1. What is it?

A **data lake** is cheap, scalable storage that holds files of any kind (CSV, JSON, Parquet, images...) and lets many engines read them: Spark, SQL, Python, Power BI. On Azure, the data lake is **Azure Data Lake Storage Gen2 (ADLS Gen2)**: a normal Azure Storage account with one setting switched on, the **hierarchical namespace**.

| What we build | Name |
|---|---|
| Storage account (ADLS Gen2) | `stfintrustdevkn` |
| Containers (one per layer) | `landing`, `bronze`, `silver`, `gold`, `rejected` |
| First data | 9 ledger files in `landing/ledger/tenant_id=.../year=.../month=.../` |
| Access | You: Storage Blob Data **Owner** · pipelines identity: Storage Blob Data **Contributor** · a T001-only reader via **ACLs** |
| Protection | Soft delete (7 days), lifecycle policy, no public access, TLS 1.2 |

### Words you'll hear in this module

| Term | Plain-English meaning |
|---|---|
| **Storage account** | The Azure resource that holds your data. Its name is part of a URL, so it's globally unique |
| **Container** (also *file system*) | A top-level folder inside the account. We use one per lake layer |
| **Blob** | A file in Azure Storage |
| **Hierarchical namespace (HNS)** | Real folders instead of fake ones. Switching it on turns Blob Storage into ADLS Gen2 |
| **`abfss://`** | The URL scheme Spark and Synapse use for ADLS Gen2: `abfss://<container>@<account>.dfs.core.windows.net/<path>` |
| **ACL** | Access Control List: read/write/execute permissions on a single folder or file |
| **Partition** | Splitting data into folders by a column value, like `tenant_id=T001/` |
| **Row format** | Stores whole rows one after another (CSV, JSON, Avro) |
| **Columnar format** | Stores each column together (Parquet, ORC). Fast for analytics |
| **Parquet** | The standard columnar file format of data lakes |
| **Delta Lake** | Parquet files **plus a transaction log**, giving database features (updates, ACID, time travel) |
| **Lifecycle policy** | Rules that move old files to cheaper tiers or delete them automatically |

---

## 2. Why do we need it? The business problem

FinTrust receives data from three banks in different shapes: database tables, monthly CSV files, JSON events. It needs **one place** where:

1. **Raw data lands unchanged**, so any result can be traced back to exactly what the bank sent (audit).
2. **Every engine can read it**: Synapse Spark for heavy transformations, serverless SQL for analysts, Fabric and the RAG assistant later.
3. **Storage is cheap** and grows without planning: years of transactions cost little in a lake, a lot in a database.
4. **Each bank's data is separate** and access can be limited per tenant.
5. **Queries are fast** even as data grows: by reading only the columns and tenants a query needs.

A database alone does 1, 4 and 5 well but is expensive at scale and hard for Spark and ML tools to share. Plain file storage does 2 and 3 but is slow and unsafe for updates. **ADLS Gen2 + Parquet/Delta** gives you all five, which is why it's the centre of the architecture from Module 1.

---

## 3. Real-world example

**On the 1st of each month**, Contoso Bank's ledger system exports last month's transactions as CSV. At FinTrust:

1. The file arrives in `landing/ledger/tenant_id=T002/year=2026/month=02/`. Nobody edits it, ever.
2. A storage event fires (Module 7). A Synapse pipeline copies it into **Bronze** as a Delta table partitioned by `tenant_id`.
3. Spark (Module 10) validates it: one row claims to belong to Fabrikam Bank (T003) although it came in Contoso's file. That row goes to `rejected/` with the reason *"tenant_id mismatch"*. The rest becomes **Silver**.
4. An analyst's query *"Contoso's February card spend"* reads only `tenant_id=T002` folders and only 3 of 11 columns, so it's fast and cheap.
5. Six months later, the lifecycle policy moves the original CSV to the **Cool** tier, and later deletes it. The Delta tables keep the history.
6. Contoso's auditors get a read-only identity that can open **only** Contoso's folders.

You'll build the storage side of every step in this module, and run steps 3 and 4 in miniature on your laptop.

---

## 4. Concepts in depth

### 4.1 Storage account choices

| Setting | Options | Our choice | Why |
|---|---|---|---|
| **Kind** | StorageV2 (general purpose v2) | StorageV2 | The only kind that supports ADLS Gen2 |
| **Performance** | Standard (HDD-backed) · Premium (SSD) | Standard | Analytics reads big files sequentially; Premium is for low-latency workloads |
| **Redundancy** | LRS (3 copies, 1 datacentre) · ZRS (3 zones) · GRS/GZRS (+ second region) | **LRS** | Cheapest. Production banking data would use ZRS or GZRS |
| **Default access tier** | Hot · Cool · Cold (and Archive per blob) | Hot | Data is read often. The lifecycle policy moves old files down |
| **Hierarchical namespace** | On / Off | **On** | This *is* ADLS Gen2. It can't be turned off once on, and turning it on later requires a migration |
| **Public blob access** | Allowed / Disabled | Disabled | No anonymous reads, ever |
| **Minimum TLS** | 1.2 | 1.2 | Older TLS versions are insecure |

### 4.2 Blob Storage vs ADLS Gen2: what the hierarchical namespace changes

Without HNS, "folders" are just part of the file name: `ledger/tenant_id=T001/file.csv` is one long name. With HNS, folders are real objects.

| | Flat Blob Storage | **ADLS Gen2 (HNS on)** |
|---|---|---|
| Folders | Simulated (name prefix) | Real directories |
| Rename / delete a folder | Copy and delete **every file** (slow, not atomic) | **One atomic operation** |
| Permissions | Container level (RBAC) | RBAC **plus ACLs per folder and file** |
| Endpoint | `blob.core.windows.net` | Also `dfs.core.windows.net` (`abfss://`) |
| Why it matters for Spark | Committing output means renaming files: slow and risky | Fast, safe commits |

### 4.3 Lake layout: containers and folders

**One container per layer** keeps permissions and lifecycle rules simple: you can grant the analytics team read on `gold` only, or delete `rejected` files after 90 days.

| Container | Holds | Format | Written by |
|---|---|---|---|
| `landing` | Files exactly as received | Source format (CSV, JSON) | Banks, Functions, Copy activities |
| `bronze` | Raw data, all history, one table per source | **Delta** | Synapse pipelines / Spark (Module 9) |
| `silver` | Cleaned, validated, de-duplicated, typed | **Delta** | Spark (Module 10) |
| `gold` | Business models: star schema, aggregates | **Delta** | Spark (Module 11) |
| `rejected` | Rows that failed validation, with the reason | **Delta** | Spark (Module 10) |

**Folder naming** uses the **Hive style** `column=value`, which Spark, Synapse and pandas understand automatically:

```text
landing/ledger/tenant_id=T001/year=2026/month=01/transactions_T001_2026-01.csv
landing/reference/tenants/tenants.csv
bronze/ledger/transactions/tenant_id=T001/part-00000-....snappy.parquet     (Module 9)
```

#### Choosing partition columns

| Rule | Good in this project | Bad |
|---|---|---|
| **Low cardinality**: tens or hundreds of values, not millions | `tenant_id` (3 values), `year`, `month` | `customer_id`, `transaction_id` |
| **Used in filters**: queries usually say `WHERE` on it | Almost every query filters one tenant | A column nobody filters on |
| **Files stay big enough**: aim for files of ~100 MB–1 GB at scale | Monthly folders | Hourly folders for small data → thousands of tiny files |
| **Tenant first** in a multi-tenant lake | `tenant_id=T001/year=2026/...` | `year=2026/tenant_id=T001/...` makes per-tenant permissions and deletion harder |

The **small files problem**: 10,000 files of 10 KB are far slower to read than one 100 MB file, because each file has overhead (open, read footer, schedule a task). Over-partitioning is the most common way to create it.

### 4.4 Tenant isolation in a data lake

| Design | How | Good | Watch out |
|---|---|---|---|
| **Folder per tenant** (we use this) | `.../tenant_id=T001/...`, ACLs per folder | One pipeline, one schema, cheap | ACLs must be set correctly; shared tables still need tenant filters |
| **Container per tenant** | `t001`, `t002` containers | Simple RBAC per container | Many containers; cross-tenant analytics harder |
| **Storage account per tenant** | `stfintrustt001`... | Strongest isolation; per-tenant keys, regions, deletion | Many resources; highest operational cost |

Folder-level separation is the first line. Later modules add more: tenant checks in Silver (Module 10), tenant-filtered serving views (Module 11) and row-level security in the databases (Module 4).

### 4.5 Access control: RBAC, ACLs, and why not keys

Azure checks access to lake data in this order:

```mermaid
flowchart LR
    REQ["Request to read<br/>landing/ledger/tenant_id=T001/file.csv"] --> RBAC{"Does the caller have an<br/>RBAC data role on the<br/>account or container?"}
    RBAC -- "Yes (e.g. Storage Blob Data Reader)" --> ALLOW["✅ Allowed<br/>(ACLs are not checked)"]
    RBAC -- "No" --> ACL{"Do the ACLs on the file<br/>and every parent folder<br/>allow it?"}
    ACL -- "Yes" --> ALLOW2["✅ Allowed"]
    ACL -- "No" --> DENY["❌ 403 Forbidden"]
```

**RBAC data roles** for Storage:

| Role | Can do | In this project |
|---|---|---|
| **Storage Blob Data Owner** | Everything, **including setting ACLs** | You (you'll set ACLs in the lab) |
| **Storage Blob Data Contributor** | Read, write, delete | `id-fintrust-dev-pipelines` (pipelines write to the lake) |
| **Storage Blob Data Reader** | Read and list | Analysts, at container scope |

> **Change from the Module 2 plan:** you get **Owner** rather than Contributor on the storage account, because only Owners (or a folder's owning user) can change ACLs. In a company this role would belong to a small platform-admin group, not every engineer.

**ACLs** give finer control, down to one folder. Each entry is `user:<object-id>:rwx`:

| Permission | On a folder | On a file |
|---|---|---|
| **r** (read) | List its contents | Read the file |
| **w** (write) | Create or delete things inside | Write or append |
| **x** (execute) | **Pass through** it to reach something below | (not used) |

Two rules people get wrong:

1. **Execute on every parent.** To read `landing/ledger/tenant_id=T001/...`, the identity needs `--x` on the container root and on `ledger`, then `r-x` on `tenant_id=T001` and below.
2. **Access ACL vs default ACL.** The *access* ACL applies to the folder now. The *default* ACL is copied to **new** children created later. Set both, or next month's file won't be readable.

**Account keys, connection strings and SAS tokens** bypass identity: anyone holding the key is effectively an admin of the whole account, and the logs can't tell who it was. Use **Microsoft Entra identities** (`--auth-mode login` in the CLI, managed identities in services). In production, shared key access is often disabled completely; Module 13 discusses that.

### 4.6 File formats

| | CSV | JSON / JSON Lines | Avro | **Parquet** | **Delta Lake** |
|---|---|---|---|---|---|
| Layout | Row | Row | Row | **Columnar** | Columnar (Parquet) + log |
| Data types | ❌ All text | Partial (string, number, bool) | ✅ Schema in file | ✅ Schema in file | ✅ + schema enforcement |
| Nested data | ❌ | ✅ | ✅ | ✅ | ✅ |
| Compression | Poor | Poor | Good | **Excellent** | Excellent |
| Read only some columns | ❌ | ❌ | ❌ | ✅ | ✅ |
| Skip data using statistics | ❌ | ❌ | ❌ | ✅ | ✅ (+ file-level stats in the log) |
| UPDATE / DELETE / MERGE | ❌ | ❌ | ❌ | ❌ (rewrite files yourself) | ✅ |
| ACID transactions, time travel | ❌ | ❌ | ❌ | ❌ | ✅ |
| Human readable | ✅ | ✅ | ❌ | ❌ | ❌ |
| Typical use | Exports from source systems | APIs, events | Streaming (Kafka, Event Hubs Capture) | Analytics files | **Lakehouse tables** (Bronze/Silver/Gold) |

**In our lake:** landing keeps the source format (CSV, JSON Lines). From Bronze onwards, everything is Delta.

### 4.7 Inside a Parquet file

```text
transactions.parquet
├── Row group 1  (e.g. up to ~1 million rows at scale)
│   ├── column chunk: tenant_id      [values + min/max statistics]
│   ├── column chunk: transaction_id
│   ├── column chunk: amount         [min=12.40, max=498,211.10]
│   └── ...
├── Row group 2 ...
└── Footer: schema, row counts, statistics for every column chunk
```

- **Column pruning:** a query on `tenant_id, amount` reads just those two column chunks.
- **Predicate pushdown:** a query `WHERE amount > 600000` reads the footer, sees `max = 498,211.10`, and skips the row group without reading it.
- **Compression and encoding:** similar values stored together compress very well. `tenant_id` has 3 distinct values, so dictionary encoding stores each value once and small numbers for the rest. Snappy is the common default; zstd compresses more.

### 4.8 Delta Lake: Parquet plus a transaction log

```text
transactions/                       ← a Delta table is just a folder
├── _delta_log/
│   ├── 00000000000000000000.json   ← commit 0: "add these Parquet files"
│   ├── 00000000000000000001.json   ← commit 1: "remove file A, add file B"
│   └── 00000000000000000010.checkpoint.parquet  ← summary every 10 commits
├── tenant_id=T001/part-....parquet
├── tenant_id=T002/part-....parquet
└── tenant_id=T003/part-....parquet
```

| Feature | How the log provides it | Used in |
|---|---|---|
| **ACID transactions** | A change is visible only when its commit file is written; readers never see half a write | Every load |
| **UPDATE / DELETE / MERGE** | Rewrite only the affected Parquet files, then commit "remove old, add new" (*copy-on-write*) | SCD2 and upserts (Module 10) |
| **Time travel** | Replay the log up to an older version: `VERSION AS OF 3` | Audits, debugging, recovering mistakes |
| **Schema enforcement / evolution** | The log holds the schema; mismatched writes fail unless you allow evolution | Payment event v2 (Module 12) |
| **File statistics** | Min/max per file in the log: skip files without opening them | Query speed |
| **VACUUM** | Physically deletes files no longer referenced (default retention 7 days) | Cost control |
| **OPTIMIZE / Z-ORDER** | Compacts small files, co-locates related data | Module 13 |

Delta is the native table format of **Synapse Spark, Databricks and Microsoft Fabric**, which is why the skills transfer directly. (Apache Iceberg is a similar open table format you may see elsewhere.)

### 4.9 Protection and cost

| Feature | Setting | What it saves you from |
|---|---|---|
| **Blob soft delete** | 7 days | Someone deletes a file by mistake |
| **Container soft delete** | 7 days | Someone deletes a whole layer |
| **Lifecycle policy** | landing → Cool after 30 days, delete after 180; rejected → delete after 90 | Paying Hot prices forever for files nobody reads |
| **Access tiers** | Hot / Cool / Cold / Archive | Cool and Cold cost less to store and more to read; Archive must be rehydrated (hours) before reading |

At our data size (a few MB), storage costs are a few rupees a month. The habits matter for the day it's terabytes.

### 4.10 The RBAC plan, updated

| Principal | Role | Scope | Module |
|---|---|---|---|
| You | Key Vault Secrets Officer | Key Vault | 2 ✅ |
| `id-fintrust-dev-pipelines` | Key Vault Secrets User | Key Vault | 2 ✅ |
| You | **Storage Blob Data Owner** | Storage account | **3** |
| `id-fintrust-dev-pipelines` | **Storage Blob Data Contributor** | Storage account | **3** |
| `id-fintrust-dev-t001-reader` | *(no role)* ACL `r-x` on T001 folders only | Folders | **3** |
| Synapse workspace identity | Storage Blob Data Contributor | Storage account | 6 |

---

## 5. Portal steps (summary)

The [lab](03-lab-adls-data-lake-file-formats.md) walks through each one with pictures:

1. Open Cloud Shell, get the latest project (`git pull`), run `03_storage_lake.sh`.
2. Inspect the account: **hierarchical namespace enabled**, redundancy, security settings.
3. Look at the five containers and browse the tenant folders in **Storage browser**.
4. Check the role assignments on the storage account.
5. Set **folder ACLs** so `id-fintrust-dev-t001-reader` can read only Northwind Bank (T001).
6. Look at data protection and the lifecycle policy.
7. Run `04_verify_storage.sh`.
8. On your laptop, run `file_formats_demo.py` and explore `local_lake/`.

---

## 6. Practical implementation

### 6.1 What gets built

```mermaid
flowchart LR
    subgraph RG["rg-fintrust-dev"]
        subgraph ST["stfintrustdevkn (ADLS Gen2)"]
            L["landing<br/>ledger/tenant_id=T00x/year/month/*.csv<br/>reference/tenants/tenants.csv"]
            B["bronze"]
            S["silver"]
            G["gold"]
            R["rejected"]
        end
        ID1["id-fintrust-dev-pipelines"]
        ID2["id-fintrust-dev-t001-reader"]
    end
    YOU["You"] -- "Storage Blob Data Owner" --> ST
    ID1 -- "Storage Blob Data Contributor" --> ST
    ID2 -. "ACL r-x: T001 folders only" .-> L
```

### 6.2 The files

| File | What it does |
|---|---|
| [`scripts/azure/03_storage_lake.sh`](../scripts/azure/03_storage_lake.sh) | Creates the account, soft delete, containers, roles, reader identity, lifecycle policy; uploads the ledger files into tenant folders. Safe to re-run |
| [`scripts/azure/lifecycle-policy.json`](../scripts/azure/lifecycle-policy.json) | The two lifecycle rules |
| [`scripts/azure/04_verify_storage.sh`](../scripts/azure/04_verify_storage.sh) | Read-only PASS / WARN / FAIL checks, including the ACLs |
| [`scripts/python/file_formats_demo.py`](../scripts/python/file_formats_demo.py) | Converts the ledger to CSV, JSON Lines, Parquet and Delta on your laptop and compares them |
| [`scripts/azure/config.sh`](../scripts/azure/config.sh) | Now also holds the container list, the reader identity, and lets you override a single taken name |

---

## 7. Explanation: the important lines

**The one flag that makes it a data lake.**

```bash
az storage account create ... --kind StorageV2 --enable-hierarchical-namespace true \
  --min-tls-version TLS1_2 --https-only true --allow-blob-public-access false
```

**Containers through the control plane.**

```bash
az storage container-rm create --storage-account "$STORAGE" --resource-group "$RG" --name landing --public-access off
```

`container-rm` goes through Azure Resource Manager, so it works immediately. The data-plane version (`az storage container create --auth-mode login`) would have to wait for your new storage role to apply.

**Uploading as yourself, not with a key.**

```bash
az storage blob upload --account-name "$STORAGE" --auth-mode login \
  --container-name landing --name "ledger/tenant_id=T001/year=2026/month=01/transactions_T001_2026-01.csv" \
  --file datasets/files/transactions/transactions_T001_2026-01.csv --overwrite true
```

`--auth-mode login` uses your Entra sign-in and your Storage Blob Data Owner role. Without it, the CLI quietly fetches the **account key**: it works, but it's exactly the habit to avoid. With HNS on, the folders in `--name` are created automatically, and you become their **owning user**.

**Tenant folders from the file name.**

```bash
if [[ $name =~ ^transactions_(T[0-9]{3})_([0-9]{4})-([0-9]{2})\.csv$ ]]; then
  tenant=${BASH_REMATCH[1]}; year=${BASH_REMATCH[2]}; month=${BASH_REMATCH[3]}
```

The folder's tenant comes from **the file the bank sent**, not from the rows inside. In Module 10 we compare the two to catch the row that claims the wrong tenant.

**In the demo: types, pruning, Delta.**

```python
typed["amount"] = pd.to_numeric(typed["amount"], errors="coerce")       # text -> number, bad -> empty
write_deltalake(delta_path, typed, partition_by=["tenant_id"])          # Parquet + _delta_log
dt.update(predicate="tenant_id = 'T001' AND transaction_id = 'T100293'", updates={"status": "'REVERSED'"})
DeltaTable(delta_path, version=0)                                       # time travel
```

---

## 8. Expected output

- [ ] `stfintrustdevkn` with **hierarchical namespace: Enabled**, LRS, TLS 1.2, public blob access disabled.
- [ ] Containers `landing`, `bronze`, `silver`, `gold`, `rejected`.
- [ ] 10 files in `landing`: 9 ledger files in `ledger/tenant_id=T00x/year=2026/month=MM/` plus `reference/tenants/tenants.csv`.
- [ ] Roles on the account: you → Storage Blob Data Owner; `id-fintrust-dev-pipelines` → Storage Blob Data Contributor.
- [ ] `id-fintrust-dev-t001-reader` with **no** Azure role, and ACLs giving it `r-x` on `tenant_id=T001` only.
- [ ] Soft delete on; lifecycle policy with 2 rules.
- [ ] `04_verify_storage.sh`: **0 failed**.
- [ ] `file_formats_demo.py` output, with roughly these sizes (exact bytes vary slightly by library version):

  | Format | Size vs CSV |
  |---|---|
  | CSV | 100% (~459 KB) |
  | JSON Lines | ~280% |
  | Parquet (1 file) | ~24% |
  | Delta (by tenant) | ~29% |

---

## 9. Common errors

| Error / symptom | Cause | Fix |
|---|---|---|
| "The name stfintrustdevkn is taken" | Storage names are global | Edit **only** the `STORAGE` line in `config.sh` (e.g. `stfintrustdevkn7`), commit it, re-run. Don't change `INITIALS`: that would rename your Key Vault |
| "Resource group ... not found" | Module 2 not done, or wrong subscription | `az account show`; run Module 2 |
| Script prints "waiting for your storage role" | New role assignments take minutes to apply | Normal. If it gives up, wait 5 minutes and re-run |
| `This request is not authorized to perform this operation using this permission` | No data-plane role yet, or you used the portal's *Access key* mode | Wait for the role; in the portal's Storage browser, switch authentication to **Microsoft Entra user account** |
| You can't see **Manage ACL** in the portal | The account was created **without** HNS | HNS can't be added by a setting change. Delete the account (it's empty apart from our files) and re-run the script |
| ACL saved but the reader still can't reach the files | Missing **execute** on a parent folder | Add `--x` (Execute) on the container and on `ledger` |
| Next month's file isn't readable by the reader | Only the **access** ACL was set | Also set the **default** ACL on `tenant_id=T001` |
| You add Storage Blob Data Reader to the reader identity "just to test", and it can now read every tenant | RBAC is checked **before** ACLs | Remove the role. Tenant-scoped access must come from ACLs (or a container per tenant) |
| Demo: `ModuleNotFoundError: deltalake` | Packages not installed | `pip install -r scripts/python/requirements.txt` |
| Demo: "Run this from the repository root" | Started from another folder | `cd C:\Projects\banking-saas-data-platform` first |
| `local_lake/` shows up in `git status` | Old `.gitignore` | `git pull` (the new `.gitignore` ignores it) |

---

## 10. Verify the AI

An engineer asked an AI assistant: *"Write Azure CLI to create a data lake and upload our files, and PySpark to save transactions as Parquet."* This came back:

```bash
az storage account create -n stfintrustdevkn -g rg-fintrust-dev --sku Standard_GRS --kind StorageV2
az storage container create -n data --account-name stfintrustdevkn --public-access blob
CONN=$(az storage account show-connection-string -n stfintrustdevkn -o tsv)
az storage blob upload-batch -d data -s datasets --connection-string "$CONN"
```

```python
(df.write.mode("overwrite")
   .partitionBy("customer_id")
   .parquet("abfss://data@stfintrustdevkn.dfs.core.windows.net/transactions"))
```

It all runs. **Find at least seven problems** before opening the answer.

<details>
<summary>Answer (open after trying)</summary>

| # | Problem | Why it matters | Better |
|---|---|---|---|
| 1 | No `--enable-hierarchical-namespace true` | It's plain Blob Storage, not ADLS Gen2: no real folders, no ACLs, slow Spark commits | Turn HNS on at creation |
| 2 | `--public-access blob` | **Anyone on the internet** can read bank data if they guess a URL | `--public-access off`, and disable public access on the account |
| 3 | Connection string (account key) | Full admin access, bypasses RBAC and auditing; it's now in shell history | `--auth-mode login` / managed identities |
| 4 | One container `data`, files uploaded flat | No layers, no tenant folders: can't set per-layer rules or per-tenant ACLs | Containers per layer, `tenant_id=` folders |
| 5 | `partitionBy("customer_id")` | High cardinality → thousands of tiny folders and files (small files problem) | `tenant_id` (+ date) |
| 6 | `customer_id` alone mixes banks | `customer_id=C00001` folder holds rows of **all three** banks | Tenant first: `tenant_id`, then date |
| 7 | `mode("overwrite")` on the whole table | One run for one tenant can wipe every tenant's data | Delta with MERGE, or overwrite only the target partition |
| 8 | Plain Parquet | No ACID, no updates, no time travel | Delta Lake |
| 9 | `Standard_GRS` for a dev lake | Roughly double the storage cost for no learning benefit | LRS in dev; ZRS/GZRS in production |

</details>

### A real one: a bug in this course's own demo

When the Delta time-travel lookup in `file_formats_demo.py` was first written, it filtered on `transaction_id` only. It ran without errors, but the "version 0" answer came from **another bank's** row with the same ID (status `SUCCESS` instead of Northwind's `FAILED`), because transaction IDs repeat in every bank. The fix (now in the script) filters on `tenant_id` **and** `transaction_id`. The same multi-tenancy mistake from Module 1, made by a human this time: the checklist applies to everyone's code.

Add this exercise to your `ai-log.md`.

---

## 11. Practice assignment

**A. Build** (follow the [lab](03-lab-adls-data-lake-file-formats.md))

1. Run `03_storage_lake.sh`, set the ACLs, run `04_verify_storage.sh`, run `file_formats_demo.py`.

**B. Understand**

2. Give two reasons the lake needs the **hierarchical namespace**.
3. From your demo output: how big were CSV, JSON Lines, Parquet and Delta? Why is JSON Lines bigger than CSV, and why is Parquet so much smaller?
4. The demo found `tenant_id = 'T002'` has **1,500** rows, although Contoso's three files hold 1,501. Where did the missing row go, and why is that dangerous once data is partitioned by `tenant_id`?
5. Why does `id-fintrust-dev-t001-reader` need `--x` on `landing` and `ledger`, but `r-x` on `tenant_id=T001`? What would happen if you also gave it **Storage Blob Data Reader** on the account?
6. Open `local_lake/delta/transactions/_delta_log/00000000000000000001.json` in VS Code. Which actions does it contain (`add`, `remove`, `commitInfo`...)? In your own words, how did Delta "update one row"?

**C. Verify the AI**

7. Do section 10. List your problems **before** opening the answer, and add the entry to `ai-log.md`.

**D. Prove it**

8. Paste the **last 8 lines** of `04_verify_storage.sh` output and section **3** of the demo output.

When finished, reply with your answers to **2–8** and **"Module 3 done"**.

---

## 12. Interview questions

1. **What's the difference between Blob Storage and ADLS Gen2?**
   ADLS Gen2 is a storage account with the hierarchical namespace enabled: real directories, atomic rename and delete, POSIX-style ACLs and the `dfs` endpoint. Analytics engines commit output faster and more safely, and access can be controlled per folder.

2. **How do you design folders in a data lake?**
   Separate layers (landing/raw, bronze, silver, gold), Hive-style partitions (`key=value`) on low-cardinality columns that queries filter on, and in a multi-tenant system the tenant first. Avoid partitions so fine that files become tiny.

3. **RBAC vs ACLs on ADLS Gen2?**
   RBAC gives coarse access at account or container scope and is evaluated first; if it grants access, ACLs aren't checked. ACLs give per-folder/file permissions for identities without a broad role. Folder access needs execute on every parent, and default ACLs so new files inherit permissions.

4. **Why Parquet instead of CSV?**
   Columnar storage with types and statistics: much smaller files, read only needed columns, skip row groups using min/max stats, and no type guessing on every read.

5. **What does Delta Lake add on top of Parquet?**
   A transaction log giving ACID commits, UPDATE/DELETE/MERGE, time travel, schema enforcement and evolution, and file-level statistics. It's the table format of Synapse Spark, Databricks and Fabric.

6. **What is the small files problem and how do you fix it?**
   Many tiny files make reads slow because each file has fixed overhead. Fix by partitioning less finely, batching writes, and compacting with OPTIMIZE (or coalesce/repartition before writing).

7. **How do you keep tenants separate in a shared data lake?**
   Tenant-first partition folders with ACLs, or containers/accounts per tenant for stronger isolation; validate that each row's tenant matches its source; enforce tenant filters or row-level security at the serving layer; test for leaks.

8. **How do you control data lake costs?**
   Right redundancy per environment, lifecycle policies to Cool/Cold/Archive and deletion, columnar compressed formats, VACUUM old Delta files, avoid scanning unnecessary data (partition and column pruning), and budgets/alerts.

9. **Why should pipelines not use storage account keys?**
   A key grants full control of the whole account, can't be scoped, and isn't tied to an identity in the logs. Managed identities with data roles are least-privilege, auditable and have nothing to leak.

10. **What does `VACUUM` do in Delta, and what's the risk?**
    It deletes data files no longer referenced by the current table versions, older than the retention period (default 7 days). Vacuuming with a short retention breaks time travel to older versions and can break long-running readers.

---

➡️ Next: **Module 4: PostgreSQL multi-tenant core-banking database** (tables and keys per tenant, row-level security, indexes, loading the data)
