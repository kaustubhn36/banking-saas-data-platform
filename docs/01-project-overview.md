# Module 1: Project Overview, Architecture, Skills Map and Tools

> **Goal of this module:** understand *what* we're building and *why*, see how every part maps to the skills an Azure Data Engineer role on a SaaS product asks for, explore the data, and get your laptop ready. No Azure resources are created yet, so this module costs nothing.

**Time needed:** 2–3 hours · **Cost:** ₹0

> **Update: Azure Free Trial edition.** This page describes the original design with Azure Synapse. The project now runs on an Azure Free Trial subscription, where Synapse workspaces and Azure Database for PostgreSQL are usually blocked, so:
>
> - **Azure Data Factory** replaces Synapse pipelines (same pipeline engine and activities).
> - **Databricks Free Edition** replaces Synapse Spark notebooks (PySpark and Delta Lake are the same).
> - The core-banking **PostgreSQL** runs on your laptop as the bank's **on-premises** system, reached through a self-hosted integration runtime.
>
> Everything else (ADLS Gen2, Azure SQL with CDC, Cosmos DB, Azure Functions, Key Vault, managed identities) is unchanged. See [Azure Free Trial edition](../README.md#azure-free-trial-edition) in the README; Module 16 maps the project back to Synapse and Fabric for interviews.

---

## 1. What is it?

**FinTrust Cloud** (fictional) sells **core banking software as a service**. Instead of each bank running its own servers, three banks share one platform:

| Tenant | Bank | Head office | Plan |
|---|---|---|---|
| `T001` | Northwind Bank | Pune | Enterprise |
| `T002` | Contoso Bank | Bengaluru | Standard |
| `T003` | Fabrikam Bank | Hyderabad | Standard |

That is a **multi-tenant SaaS** product. FinTrust Cloud needs a **data platform** that collects data from all its systems, cleans it, and gives each bank (and FinTrust's own teams) trusted reports, while never mixing one bank's data with another's.

You'll build that platform on **Azure Synapse Analytics**, with PostgreSQL, Azure SQL, Cosmos DB, Azure Functions, Delta Lake, Key Vault and GitHub Actions.

### Words you'll hear in every module

| Term | Plain-English meaning |
|---|---|
| **Tenant** | One customer organisation of a SaaS product. Here, one bank |
| **Multi-tenant** | Many tenants share the same software and infrastructure, with their data kept logically separate |
| **Tenant isolation** | Guarantees that tenant A can never see tenant B's data |
| **OLTP** | The operational database the application writes to all day (PostgreSQL here) |
| **Data lake** | Cheap, scalable storage for files of any format (ADLS Gen2) |
| **Medallion architecture** | Bronze (raw) → Silver (clean) → Gold (business-ready) layers |
| **Incremental load** | Copy only new or changed data since the last run |
| **CDC (change data capture)** | The database itself records every insert, update and delete so you can copy just the changes |
| **Event-driven** | Work starts when something happens (a file arrives, an API call is made), not on a fixed clock |
| **Delta Lake** | A table format on top of Parquet files that adds transactions, updates/MERGE and time travel |
| **Managed identity** | An Azure identity for a service, with no password to manage or leak |

---

## 2. Why do we need it? The business problem

FinTrust Cloud's data is scattered:

| System | Technology | What it holds |
|---|---|---|
| Core banking app | **Azure Database for PostgreSQL** | Branches, customers, accounts, loans for all 3 banks |
| Card processing platform | **Azure SQL Database** | Card transactions, captured with **CDC** |
| Each bank's ledger system | **CSV files** dropped into the lake monthly | Account transactions |
| Payments API | HTTP events → **Azure Function** → **Cosmos DB** | Bill, EMI and card payments in real time |

Today nobody can answer simple questions across these systems:

- *How much money moved through Contoso Bank's accounts last month, by channel?*
- *Which customers have a loan in default **and** spent heavily on their card?*
- *Is any bank's data showing up in another bank's report?* (A compliance nightmare in banking.)

And the data is messy: duplicates, missing values, impossible dates, wrong codes, and even a row filed under the wrong tenant.

### What the platform will deliver

1. All sources ingested automatically, **incrementally**, into one lake.
2. Every record validated; bad records quarantined with a reason.
3. A **tenant-aware star schema** in Gold that every bank can query, seeing only its own data.
4. Near-real-time payment events through an **event-driven** path.
5. Security by design (**Managed Identity, RBAC, Key Vault, tenant isolation**), monitoring, and **CI/CD**.
6. An **AI assistant** that answers questions about the Gold data (RAG), plus a look at **Microsoft Fabric**.

---

## 3. Real-world example

Construction, accounting, HR, health and banking software companies all run SaaS products like this. A typical day for a data engineer on such a team:

- 02:00 A Synapse pipeline loads yesterday's changed rows from the application database for **all tenants** in one run, using a watermark.
- 02:20 Spark notebooks clean the data and MERGE it into Silver Delta tables, partitioned by tenant.
- 06:00 A new customer bank is onboarded. Because the pipelines are **metadata-driven**, adding the tenant is one new row in a control table, not new code.
- 11:00 An Azure Function receives a burst of events from the payments API; the Cosmos DB change feed brings them into the lake within minutes.
- 15:00 The engineer asks an AI assistant to draft a PySpark data-quality rule, then **reviews, tests and fixes** what it produced before opening a pull request.
- 16:00 GitHub Actions validates the change and deploys it to the test workspace.

You'll build every one of those pieces.

---

## 4. Architecture

![Architecture](images/module-01/architecture.png)

The diagram source is [`architecture/architecture.mmd`](../architecture/architecture.mmd).

### 4.1 The medallion layers in the lake

| Layer | Holds | Rules | Example |
|---|---|---|---|
| `landing/` | Files exactly as sources drop them | Temporary inbox | `transactions_T001_2026-01.csv` |
| **Bronze** | Raw copy of every source, as Delta, plus `_ingested_at`, `_source`, `_batch_id` | Append only, never edited | Every customer row PostgreSQL sent, including bad ones |
| **Silver** | Cleaned, typed, de-duplicated, validated, **per tenant** | Data quality rules, MERGE, SCD2 history | `C00065` of `T002` once, with the newest phone number |
| **Gold** | Star schema for reporting | Business logic written once | `fact_transactions` with `dim_customer`, `dim_date`, `dim_tenant` |
| `rejected/` | Rows that failed a rule, plus the reason | Reviewed by operations | A ledger row with amount `"1,250.50"` |

### 4.2 Data flow in plain English

1. **Relational sources:** Synapse pipelines read **PostgreSQL** incrementally (watermark on `updated_at`) and **Azure SQL** through **CDC**, and write Bronze.
2. **Files:** when a ledger file lands in `landing/`, a **storage event trigger** starts a pipeline that copies it to Bronze.
3. **Events:** the payments API calls an **Azure Function**, which validates the event and writes it to **Cosmos DB** (partition key `/tenantId`). A pipeline reads the **change feed** into Bronze.
4. **Clean:** **Spark notebooks** read Bronze, apply data-quality rules, MERGE into Silver Delta tables, and send bad rows to `rejected/`.
5. **Model:** Spark builds the Gold star schema; the **serverless SQL pool** exposes it as views, with a tenant filter for isolation.
6. **Use:** reports query the views; **Fabric** reads Gold through a OneLake shortcut; an **Azure OpenAI RAG** assistant answers questions over Gold.
7. **Run safely:** **Managed Identities** and **Key Vault** for access, **monitoring and alerts** for failures, **GitHub Actions** for deployment.

### 4.3 Why each technology?

| Technology | Role here | Why this one |
|---|---|---|
| **Azure Synapse Analytics** | Pipelines, Spark notebooks, serverless SQL in one workspace | One service for orchestration, big-data processing and SQL. Widely used in existing enterprise platforms |
| **Azure Database for PostgreSQL (Flexible Server)** | Core banking OLTP | Popular open-source database behind many SaaS products. Supports row-level security for tenant isolation |
| **Azure SQL Database** | Card platform | Microsoft's managed SQL Server, with built-in **CDC** |
| **Azure Cosmos DB (NoSQL)** | Payment events store | Fast, schemaless JSON storage; partition key per tenant; **change feed** for downstream processing |
| **Azure Functions** | API endpoint and event handlers | Serverless: runs on demand and is free at low volumes |
| **ADLS Gen2 + Delta Lake** | The lake | Cheap storage; Delta adds ACID, MERGE and time travel on Parquet |
| **Key Vault, Managed Identity, RBAC** | Security | No passwords in code or Git; least-privilege access |
| **GitHub + GitHub Actions** | Source control, CI/CD | Industry standard; Synapse has built-in Git integration |
| **Azure OpenAI / Microsoft Foundry** | RAG assistant (optional) | Shows LLM features built on top of a data platform |
| **Microsoft Fabric** | Exposure / comparison | Microsoft's newer unified analytics platform (see below) |

### 4.4 Synapse and Fabric: what you should know

Microsoft positions **Microsoft Fabric** as the modernization path for Synapse and Data Factory workloads, while Synapse remains a supported, widely deployed service. Many companies run Synapse in production today and are planning or doing migrations. That's why this project builds on **Synapse** (what the role asks for) and finishes with **Fabric exposure** (Module 16). Being able to explain both, and how to move from one to the other, is valuable in interviews.

### 4.5 SQL vs Spark SQL vs PySpark

| | T-SQL / PostgreSQL SQL | Spark SQL | PySpark |
|---|---|---|---|
| Runs on | One database server | Spark cluster | Spark cluster |
| Best for | OLTP, source queries, serverless SQL views | Set-based transforms on big data | Complex logic, reusable functions, DQ frameworks |
| In this project | Modules 4, 5, 11 | Modules 9–11 | Modules 9–12 |

---

## 5. Skills map: what this project proves

Each line is a skill the target role asks for, where you practise it, and the **evidence** that ends up in your GitHub repo.

| Skill area | Module(s) | Evidence in the repo |
|---|---|---|
| Synapse pipelines (activities, parameters, triggers) | 6, 7, 8 | Synapse pipeline JSON in Git, run history screenshots |
| Spark notebooks, PySpark, Delta Lake | 9, 10, 11 | Notebooks for Bronze, Silver, Gold |
| SQL pools (serverless; dedicated concepts) | 6, 11, 13 | Serverless views; distribution and partitioning notes |
| Ingestion from multiple sources | 4, 5, 7, 12 | PostgreSQL, Azure SQL, files, Cosmos DB all in Bronze |
| Incremental loading, **CDC** | 8 | Watermark control table, CDC pipeline, idempotency tests |
| PostgreSQL / Azure SQL / Cosmos DB | 4, 5, 12 | DDL, RLS policies, CDC setup, Cosmos container design |
| SQL and data modelling | 4, 11 | Multi-tenant OLTP model and Gold star schema |
| Azure Functions, event-driven processing | 12 | Function code + tests |
| Monitoring, troubleshooting, performance tuning | 13 | Logging tables, alert rules, before/after tuning results |
| Managed Identity, RBAC, Key Vault | 2, then everywhere | Role assignment scripts; no secrets anywhere in Git |
| CI/CD, Git, collaborative development | 14 | GitHub Actions workflows, pull requests, branch strategy |
| AI-assisted engineering (prompting + verification) | All modules, 15 | "Verify the AI" exercises; a prompt log; AI review checklist |
| Agentic AI workflows | 15 | A multi-step task done with an AI agent, with review notes |
| Azure OpenAI / RAG over a data platform | 15 | RAG notebook or function over Gold data |
| Microsoft Fabric exposure | 16 | OneLake shortcut + lakehouse notes |

---

## 6. AI-assisted engineering in this project

Modern data teams write code **with** AI assistants such as GitHub Copilot, ChatGPT and Claude Code. The skill employers look for isn't only "can use AI" but **can tell when the AI is wrong**. So every module from Module 2 onwards has a **"Verify the AI"** exercise.

### The rules

1. **You own every line you commit.** AI output is a draft, never the final answer.
2. **Never paste secrets, real customer data or company code** into an AI tool. This project's data is fictional, so it's safe to share.
3. **Verify before you ship**, using the checklist below.
4. **Keep a prompt log** (`ai-log.md`, from Module 2): what you asked, what came back, what you changed and why. It's great interview material.

### The verification checklist

| Check | Question to ask yourself |
|---|---|
| ✅ Correctness | Does it run? Does the result match a number I can calculate independently? |
| ✅ Edge cases | NULLs, duplicates, empty input, wrong formats, time zones? |
| ✅ Multi-tenancy | Does every join and filter include `tenant_id`? Could one tenant's data leak into another's? |
| ✅ Incremental logic | Is it idempotent (safe to re-run)? What happens to late or updated rows? |
| ✅ Security | Any hard-coded secret, connection string, or over-broad permission? |
| ✅ Performance | Full table scan? Cross join? Unpartitioned write? Too many small files? |
| ✅ Hallucination | Does that function, setting or API **actually exist** in this version? Check the docs |

### Example: why the multi-tenancy check matters

Ask an assistant *"Join customers to accounts in SQL"* and you'll often get:

```sql
SELECT c.first_name, a.account_id
FROM customers c
JOIN accounts a ON a.customer_id = c.customer_id;   -- ❌ looks right, is wrong here
```

In this project `C00001` exists **three times** (once per bank), so this join matches each account to the customers of **all three banks**. The correct join is:

```sql
JOIN accounts a
  ON a.tenant_id   = c.tenant_id      -- ✅ same bank
 AND a.customer_id = c.customer_id
```

The AI's answer would pass a quick look and still leak data between banks. Spotting that is exactly the judgement the role asks for.

---

## 7. Practical implementation: prerequisites

### 7.1 Accounts

| Account | Notes |
|---|---|
| **Azure subscription** | You'll arrange this yourself. Any subscription where you are **Owner** works. Set a budget alert first thing in Module 2 |
| **GitHub** | Your existing account |
| **AI assistant** | At least one of: GitHub Copilot (free tier available), Claude, ChatGPT |

### 7.2 Software on your laptop

| Tool | Why | Check it works |
|---|---|---|
| **VS Code** | Main editor | Opens |
| VS Code extensions: **PostgreSQL**, **SQL Server (mssql)**, **Python**, **Jupyter**, **Azure Functions**, **Azure Resources** | Query databases, run notebooks, build functions | Extensions show in the sidebar |
| **Git** | Version control | `git --version` |
| **Python 3.11+** | Data generator, local tests | `python --version` |
| **Azure CLI** | Scripts in later modules (or use Cloud Shell) | `az --version` |
| **Azure Functions Core Tools v4** | Run functions locally (Module 12) | `func --version` |
| SSMS or DBeaver (optional) | You already have them | |

> **Note:** Microsoft retired **Azure Data Studio** in early 2026 and recommends **VS Code with the mssql extension** instead. This project uses VS Code.

### 7.3 Naming convention

| Resource | Pattern | Name in this project |
|---|---|---|
| Resource group | `rg-<project>-<env>` | `rg-fintrust-dev` |
| Storage account (ADLS) | `st<project><env><initials>` | `stfintrustdevkn` |
| Synapse workspace | `syn-<project>-<env>-<initials>` | `syn-fintrust-dev-kn` |
| Spark pool | `sp<purpose>` | `spsmall` |
| PostgreSQL server | `psql-<project>-<env>-<initials>` | `psql-fintrust-dev-kn` |
| Azure SQL server / database | `sql-<project>-<env>-<initials>` / `sqldb-cards` | `sql-fintrust-dev-kn` / `sqldb-cards` |
| Cosmos DB account | `cosmos-<project>-<env>-<initials>` | `cosmos-fintrust-dev-kn` |
| Function app | `func-<project>-<env>-<initials>` | `func-fintrust-dev-kn` |
| Key Vault | `kv-<project>-<env>-<initials>` | `kv-fintrust-dev-kn` |
| Managed identity (user-assigned) | `id-<project>-<env>-<purpose>` | `id-fintrust-dev-pipelines` |
| Budget | `budget-<project>-<period>` | `budget-fintrust-monthly` |

Several names must be **globally unique**. If one is taken, add digits and use the new name everywhere.

### 7.4 Region

Use **one region** for everything, for example **Central India** or **South India**. If a service isn't available in your region or your subscription type, pick the nearest region that has all of them and keep everything there.

### 7.5 Cost plan (read before Module 2)

| Service | Charged when | How we keep it cheap |
|---|---|---|
| ADLS Gen2 | Per GB stored + operations | Our data is ~1 MB: practically free |
| Synapse serverless SQL | Per TB of data scanned | Tiny data, tiny cost |
| **Synapse Spark pool** | Per minute the pool runs | **Smallest node size, auto-pause after 15 minutes.** The biggest cost risk |
| Dedicated SQL pool | Per hour while running | **Optional.** If you try it, pause it immediately after use |
| PostgreSQL Flexible Server | Per hour while running | **Burstable** tier; **stop the server** when not studying |
| Azure SQL Database | Per use | Use the **free offer / serverless** tier with auto-pause |
| Cosmos DB | Per request unit + storage | **Free tier** or **serverless** |
| Azure Functions | Per execution | Consumption plan: free at our volume |
| Azure OpenAI | Per token | **Optional** module; small prompts only |
| Key Vault | Per 10,000 operations | Practically free |

Check current prices in the **Azure pricing calculator**, since they change.

**Golden rules**

1. Everything goes in **one resource group**, so one delete cleans it all.
2. **Budget alert** before creating anything else (Module 2).
3. Before closing your laptop: Spark pool **paused**, PostgreSQL **stopped**, any dedicated SQL pool **paused**.

---

## 8. Explanation: the sample data

Full column definitions are in [`datasets/README.md`](../datasets/README.md).

| Dataset | Rows | Lives in | Teaches |
|---|---|---|---|
| `tenants.csv` | 3 | PostgreSQL | Reference data |
| `postgres/branches.csv` | 19 | PostgreSQL | Full load |
| `postgres/customers.csv` | 603 | PostgreSQL | Watermark incremental, SCD2 |
| `postgres/accounts.csv` | 901 | PostgreSQL | Watermark incremental |
| `postgres/loans.csv` | 150 | PostgreSQL | Watermark incremental |
| `azure_sql/card_transactions.csv` | 1,500 | Azure SQL | CDC |
| `files/transactions/*.csv` | 9 files, ~4,500 rows | ADLS `landing/` | File ingestion, event trigger |
| `events/payment_events.jsonl` | 601 | Function → Cosmos DB | Event-driven, change feed, schema drift |

Key multi-tenant fact: **business IDs restart per tenant**, so every key is **(`tenant_id`, id)**.

---

## 9. Expected output (after this module)

- [ ] You can explain multi-tenancy, tenant isolation and the medallion layers in your own words.
- [ ] You can name which source each dataset comes from, and its load pattern.
- [ ] Tools from 7.2 are installed and the "check it works" commands succeed.
- [ ] The project folder is on your laptop and you've opened the datasets.
- [ ] You've answered the exploration questions in section 11.

---

## 10. Common errors

| Problem | Cause | Fix |
|---|---|---|
| `python` not recognised | Not on PATH | Reinstall Python and tick **Add python.exe to PATH**, or use `py` |
| `az` not recognised | Azure CLI not installed | Install it, or use **Cloud Shell** in the portal |
| CSV opens in Excel as one column | Regional list separator | Excel → **Data → From Text/CSV** → delimiter **Comma**. Don't save over the file |
| `.jsonl` shows as one long line | Viewer doesn't understand JSON Lines | Open in VS Code: one event per line |
| Numbers look different from mine after regenerating | Script edited | Use the files from the repo, or run the script unchanged |

---

## 11. Practice assignment

**A. Set up**

1. Install the tools in 7.2 and run each "check it works" command.
2. Put the project folder on your laptop, for example `C:\Projects\banking-saas-data-platform`, and open it in VS Code.

**B. Explore the data.** Use any tool you like (VS Code, DBeaver's CSV driver, Python/pandas, or Excel *read-only*).

3. How many customers does each tenant have? Why is the total 603, not 600?
4. How many customers have `customer_id = 'C00001'`? What is the correct unique key of the customers table?
5. In `transactions_T002_2026-02.csv`, find a row whose `tenant_id` is **not** `T002`. Why is this dangerous in a SaaS platform?
6. In `transactions_T002_2026-02.csv`, find the `transaction_id` that appears twice. What's different between the two rows, and which one should win?
7. In `payment_events.jsonl`, find the event with `schemaVersion` = 2. What extra field does it have? What could break downstream?

**C. Verify the AI (your first one)**

8. Ask an AI assistant: *"Write SQL to count accounts per customer, joining customers and accounts."* Check its answer against the multi-tenancy rule in section 6. Did it include `tenant_id` in the join? Write down what you asked, what you got and what you fixed. This is the first entry of your prompt log.

**D. Draw**

9. Redraw the architecture from memory (paper or draw.io). Label which **identity** each arrow would use (you'll learn this in Module 2).

When finished, reply with your answers to **3–8** and **"Module 1 done"**.

---

## 12. Interview questions

1. **What is multi-tenancy, and what are the common ways to store tenant data?**
   Many customers share one system. Data can be separated by a **tenant column** in shared tables (cheapest, needs strict filtering), a **schema per tenant**, or a **database per tenant** (strongest isolation, highest cost). This project uses a tenant column with enforced filtering.

2. **How do you prevent one tenant seeing another tenant's data in a data platform?**
   Include `tenant_id` in every key and join; enforce row-level security in the source and in serving views; partition storage by tenant; test for cross-tenant leaks; give each consumer access only to its tenant's view.

3. **Explain the medallion architecture.**
   Bronze keeps raw, append-only history; Silver holds clean, conformed data; Gold holds business-ready models. Raw history makes reprocessing and audit possible.

4. **Watermark incremental load vs CDC: what's the difference?**
   A watermark selects rows with `updated_at > last_value`; it's simple but misses hard deletes and depends on the column being maintained. CDC reads the database's change log, so it captures inserts, updates **and deletes** in order, at the cost of setup and retention management.

5. **Why Delta Lake instead of plain Parquet?**
   ACID transactions, MERGE/UPDATE/DELETE, schema enforcement and evolution, and time travel, all on open Parquet files.

6. **Synapse vs Microsoft Fabric?**
   Synapse is a PaaS workspace you provision and size (Spark pools, SQL pools, pipelines). Fabric is a SaaS platform built around OneLake and capacity-based billing, and Microsoft's recommended modernization path. Pipelines, Spark notebooks and Delta skills transfer directly.

7. **How do you use AI tools in data engineering without lowering quality?**
   Use them for drafts, tests and docs; never share secrets or real customer data; verify correctness, edge cases, tenant filters, idempotency, security and performance; keep the human accountable for every merge.

8. **When would you pick Cosmos DB over a relational database?**
   High-volume, flexible-schema JSON with known access patterns by a partition key (here `tenantId`), global distribution, or a change feed for event-driven processing. Relational databases are better for complex joins and strict relational integrity.

---

➡️ Next: **Module 2: Azure foundations and security** (resource group, budget, RBAC, Managed Identity, Key Vault)
