# Multi-Tenant Banking SaaS Data Platform on Azure

**A hands-on, end-to-end Azure data engineering project: a SaaS platform that serves several banks (tenants) from one data platform, built with Azure Data Factory, Databricks (PySpark, Delta Lake), PostgreSQL, Azure SQL (CDC), Cosmos DB, Azure Functions, ADLS Gen2, Key Vault and GitHub Actions, using AI-assisted engineering throughout. Designed to run on an Azure Free Trial subscription.**

![Azure Data Factory](https://img.shields.io/badge/Azure%20Data%20Factory-0078D4?logo=microsoftazure&logoColor=white)
![Databricks](https://img.shields.io/badge/Databricks-FF3621?logo=databricks&logoColor=white)
![PySpark](https://img.shields.io/badge/PySpark-E25A1C?logo=apachespark&logoColor=white)
![Delta Lake](https://img.shields.io/badge/Delta%20Lake-003366)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?logo=postgresql&logoColor=white)
![Azure SQL](https://img.shields.io/badge/Azure%20SQL-CC2927?logo=microsoftsqlserver&logoColor=white)
![Cosmos DB](https://img.shields.io/badge/Cosmos%20DB-0078D4?logo=microsoftazure&logoColor=white)
![Azure Functions](https://img.shields.io/badge/Azure%20Functions-0062AD?logo=azurefunctions&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)

> 🚧 **Work in progress.** The project is built module by module. The tracker below shows what's complete.

## Azure Free Trial edition

Everything here is designed to work on an **Azure Free Trial** subscription, where some services can't be created and quota increases need an upgrade:

| Need | Used here | Why |
|---|---|---|
| Core-banking source database | **PostgreSQL on your laptop**, playing the bank's on-premises system | Azure Database for PostgreSQL is usually blocked on Free Trial (`SkuNotAvailable`). Reaching an on-premises database through a self-hosted integration runtime is a common real-world pattern |
| Card platform with CDC | **Azure SQL Database free offer** | Free monthly allowance; CDC is a SQL Server/Azure SQL feature |
| Payment events | **Cosmos DB free tier** + **Azure Functions** (consumption plan) | Both have free allowances |
| Pipelines / orchestration | **Azure Data Factory** | Same pipeline engine and activities as Synapse pipelines; small runs are covered by the trial credit |
| Spark notebooks, Delta Lake | **Databricks Free Edition** | Free serverless Spark. Synapse workspaces and Spark pools are often blocked on Free Trial |
| Data lake | **ADLS Gen2** (Module 3) | Small storage costs, covered by the trial credit |

Synapse and Microsoft Fabric still matter for the job description: Module 16 maps every piece of this project to its Synapse and Fabric equivalent (and uses the Fabric free trial if you have it).

## What this project does

**FinTrust Cloud** is a fictional software company that runs core banking as a **multi-tenant SaaS**: one platform, several customer banks (tenants), each bank's data strictly separated. The data platform:

1. **Ingests** data from four kinds of source: an on-premises **PostgreSQL** core-banking database (via a self-hosted integration runtime), an **Azure SQL** card platform with **CDC**, monthly **ledger files**, and **payment events** that arrive through an **Azure Function** into **Cosmos DB**.
2. **Loads incrementally:** only new and changed rows, using watermarks, CDC and the Cosmos DB change feed.
3. **Cleans and validates** in **Databricks (PySpark) notebooks**, writing **Delta Lake** tables per layer (Bronze → Silver → Gold), with bad rows sent to `rejected` with a reason.
4. **Models** a tenant-aware star schema and serves it through **Databricks SQL** and an **AI (RAG) assistant**, with a mapping to **Synapse** and **Microsoft Fabric**.
5. **Secures** everything with **Managed Identities, RBAC and Key Vault**, and keeps every tenant's data isolated.
6. **Ships** through **Git and GitHub Actions** CI/CD, with monitoring and performance tuning.

![Architecture](docs/images/module-01/architecture.png)

> The diagram above shows the original Synapse-based design. In the Free Trial edition, Data Factory replaces Synapse pipelines and Databricks Free Edition replaces Synapse Spark; the diagram is updated when Module 6 is published.

## Skills this project demonstrates

Built to cover the skill set of a typical **Azure Data Engineer (5–8 years) role on a SaaS, multi-tenant product**:

| Skill | Where in this project |
|---|---|
| Pipelines (Data Factory, same engine as Synapse pipelines), Spark notebooks, SQL | Modules 6–11; Synapse and Fabric mapping in Module 16 |
| Ingestion, transformation, incremental loading from multiple sources | Modules 7–10 |
| Incremental loads, **CDC**, performance tuning | Modules 8, 13 |
| PostgreSQL, Azure SQL, **Cosmos DB** (relational + NoSQL) | Modules 4, 5, 12 |
| SQL and data modelling | Modules 4, 11 |
| Azure Functions, event-driven / asynchronous processing | Module 12 |
| Monitoring and troubleshooting pipelines | Module 13 |
| Azure security: **Managed Identity, RBAC, Key Vault** | Module 2, used everywhere |
| Delta Lake / Parquet, Databricks, Microsoft Fabric exposure | Modules 3, 9–11, 16 |
| CI/CD, Git, collaborative development | Module 14 |
| **AI-assisted and agentic engineering**: prompting, verifying AI-generated SQL and code | Every module ("Verify the AI") + Module 15 |
| Azure OpenAI / Microsoft Foundry, **RAG over a data platform** | Module 15 |

## Learning modules

| # | Module | Status |
|---|---|---|
| 1 | [Project overview, architecture, skills map, tools](docs/01-project-overview.md) | ✅ Available |
| 2 | [Azure foundations and security: resource group, budget, RBAC, Managed Identity, Key Vault](docs/02-azure-foundations-security.md) · [Lab](docs/02-lab-azure-foundations-security.md) | ✅ Available |
| 3 | [ADLS Gen2 data lake and file formats (CSV, JSON, Parquet, Delta)](docs/03-adls-data-lake-file-formats.md) · [Lab](docs/03-lab-adls-data-lake-file-formats.md) | ✅ Available |
| 4 | [PostgreSQL: multi-tenant core-banking database (keys, RLS, indexes)](docs/04-postgresql-multitenant-core-banking.md) · [Lab](docs/04-lab-postgresql-multitenant-core-banking.md) | ✅ Available |
| 5 | [Azure SQL Database (free offer) with CDC, and Cosmos DB (free tier, NoSQL modelling)](docs/05-azure-sql-cdc-cosmos-db.md) · [Lab](docs/05-lab-azure-sql-cdc-cosmos-db.md) | ✅ Available |
| 6 | Azure Data Factory: factory, linked services, Git, self-hosted integration runtime to the on-premises PostgreSQL | ⬜ Next |
| 7 | Data Factory pipelines: activities, parameters, metadata-driven ingestion into the lake | ⬜ |
| 8 | Incremental loading and CDC: watermarks, change tables, idempotency | ⬜ |
| 9 | Databricks notebooks I: PySpark fundamentals and the Bronze layer (Databricks Free Edition) | ⬜ |
| 10 | Databricks notebooks II: Silver layer, data quality, dedup, SCD2, MERGE | ⬜ |
| 11 | Gold layer and data modelling: star schema, Databricks SQL views | ⬜ |
| 12 | Event-driven processing: Azure Functions, Cosmos DB change feed | ⬜ |
| 13 | Monitoring, troubleshooting and performance tuning | ⬜ |
| 14 | CI/CD and collaboration: branches, pull requests, GitHub Actions | ⬜ |
| 15 | AI-assisted and agentic engineering, RAG over the data platform | ⬜ |
| 16 | Synapse and Microsoft Fabric mapping, end-to-end testing, portfolio and interview prep | ⬜ |

Each module has a **theory page** (what, why, real-world example, implementation, expected output, common errors, assignment, interview questions) and, where there are Azure portal steps, a **step-by-step lab with pictures**.

## Repository structure (current)

```text
banking-saas-data-platform/
├── README.md
├── LICENSE
├── .gitignore
├── ai-log.md                         Prompt log: how AI was used, checked and corrected
├── .github/workflows/
│   ├── generate-datasets.yml         CI: regenerates the datasets with GitHub Actions
│   └── render-lab-pictures.yml       CI: renders the lab pictures from tools/lab-pictures
├── architecture/
│   └── architecture.mmd              Architecture diagram source (Mermaid)
├── datasets/                         Fictional multi-tenant data with planted quality problems
│   ├── README.md                     Data dictionary
│   ├── tenants.csv                   3 tenant banks
│   ├── postgres/                     Core banking: branches, customers, accounts, loans
│   ├── azure_sql/                    Card platform: card_transactions (CDC source)
│   ├── files/transactions/           Ledger files, one per tenant per month (9 files)
│   └── events/                       Payment events (JSON Lines) for the Azure Function
├── docs/
│   ├── 01-project-overview.md        Module 1
│   ├── 02-azure-foundations-security.md       Module 2 theory
│   ├── 02-lab-azure-foundations-security.md   Module 2 step-by-step lab
│   ├── 03-adls-data-lake-file-formats.md      Module 3 theory
│   ├── 03-lab-adls-data-lake-file-formats.md  Module 3 step-by-step lab
│   ├── 04-postgresql-multitenant-core-banking.md      Module 4 theory
│   ├── 04-lab-postgresql-multitenant-core-banking.md  Module 4 step-by-step lab
│   ├── 05-azure-sql-cdc-cosmos-db.md          Module 5 theory
│   ├── 05-lab-azure-sql-cdc-cosmos-db.md      Module 5 step-by-step lab
│   └── images/                       Diagrams and lab pictures, one folder per module
├── sql/
│   ├── azure_sql/                    Module 5: card schema, load procedure, CDC, activity, read changes, 06_verify.sql
│   └── postgres/                     Module 4: schemas, lookup tables, core tables, load, RLS, tests, run_all.psql, 07_verify.sql
├── scripts/
│   ├── generate_datasets.py          Reproducible data generator (seeded)
│   ├── azure/
│   │   ├── config.sh                 Every Azure resource name, in one place (no secrets)
│   │   ├── 01_foundation.sh          RG, providers, managed identity, Key Vault, roles, secrets
│   │   ├── 02_verify_foundation.sh   Read-only PASS/FAIL checks
│   │   ├── 03_storage_lake.sh        ADLS Gen2 account, layer containers, roles, uploads
│   │   ├── 04_verify_storage.sh      Read-only checks, including tenant ACLs
│   │   ├── 05_postgres.sh            Optional (Pay-As-You-Go): Azure PostgreSQL server + load
│   │   ├── 06_verify_postgres.sh     Optional: checks for the Azure PostgreSQL server
│   │   ├── pg_power.sh               Optional: status / start / stop the Azure server
│   │   ├── 07_sql_cosmos.sh          Azure SQL free database + Cosmos DB free-tier account, container
│   │   ├── 08_load_sql_cosmos.sh     Schema, CSV load, CDC on, Cosmos data role, event upsert
│   │   ├── 09_verify_sql_cosmos.sh   Read-only checks: free settings, partition key, CDC, counts
│   │   ├── sql_run.sh                Run a .sql file (or interactive sqlcmd) with the password from Key Vault
│   │   └── lifecycle-policy.json     Cool/delete rules for landing and rejected
│   ├── local/
│   │   ├── setup_postgres.ps1        Module 4 on your laptop (Windows): create, load, verify
│   │   └── setup_postgres.sh         The same for macOS / Linux / Git Bash
│   └── python/
│       ├── check_key_vault.py        Reads a secret with DefaultAzureCredential (never prints it)
│       ├── csv_to_sql_inserts.py     CSV → T-SQL INSERT batches for sqlcmd (Module 5)
│       ├── load_payment_events.py    Upserts payment events into Cosmos DB, compares RU costs
│       ├── file_formats_demo.py      CSV vs JSON vs Parquet vs Delta, on your laptop
│       └── requirements.txt
└── tools/
    └── lab-pictures/                 Source of the lab pictures (rendered by CI)
```

Folders for Data Factory pipelines, notebooks, functions and CI/CD workflows are added as each module is completed.

## Data and security

- All data is **fictional**. Tenant names are Microsoft's sample company names; emails use `example.com`.
- No passwords, keys or connection strings are stored here. Services authenticate with **Managed Identities**; unavoidable secrets live in **Azure Key Vault**. `.gitignore` blocks common secret files.

## License

[MIT](LICENSE)
