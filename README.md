# Multi-Tenant Banking SaaS Data Platform on Azure Synapse

**A hands-on, end-to-end Azure data engineering project: a SaaS platform that serves several banks (tenants) from one data platform, built with Azure Synapse pipelines and Spark notebooks, PostgreSQL, Azure SQL (CDC), Cosmos DB, Azure Functions, Delta Lake, Key Vault and GitHub Actions, using AI-assisted engineering throughout.**

![Azure Synapse](https://img.shields.io/badge/Azure%20Synapse-0078D4?logo=microsoftazure&logoColor=white)
![PySpark](https://img.shields.io/badge/PySpark-E25A1C?logo=apachespark&logoColor=white)
![Delta Lake](https://img.shields.io/badge/Delta%20Lake-003366)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?logo=postgresql&logoColor=white)
![Azure SQL](https://img.shields.io/badge/Azure%20SQL-CC2927?logo=microsoftsqlserver&logoColor=white)
![Cosmos DB](https://img.shields.io/badge/Cosmos%20DB-0078D4?logo=microsoftazure&logoColor=white)
![Azure Functions](https://img.shields.io/badge/Azure%20Functions-0062AD?logo=azurefunctions&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)

> 🚧 **Work in progress.** The project is built module by module. The tracker below shows what's complete.

## What this project does

**FinTrust Cloud** is a fictional software company that runs core banking as a **multi-tenant SaaS**: one platform, several customer banks (tenants), each bank's data strictly separated. The data platform:

1. **Ingests** data from four kinds of source: a **PostgreSQL** core-banking database, an **Azure SQL** card platform with **CDC**, monthly **ledger files**, and **payment events** that arrive through an **Azure Function** into **Cosmos DB**.
2. **Loads incrementally:** only new and changed rows, using watermarks, CDC and the Cosmos DB change feed.
3. **Cleans and validates** in **Synapse Spark notebooks**, writing **Delta Lake** tables per layer (Bronze → Silver → Gold), with bad rows sent to `rejected` with a reason.
4. **Models** a tenant-aware star schema and serves it through the **serverless SQL pool**, **Microsoft Fabric** and an **AI (RAG) assistant**.
5. **Secures** everything with **Managed Identities, RBAC and Key Vault**, and keeps every tenant's data isolated.
6. **Ships** through **Git and GitHub Actions** CI/CD, with monitoring and performance tuning.

![Architecture](docs/images/module-01/architecture.png)

## Skills this project demonstrates

Built to cover the skill set of a typical **Azure Data Engineer (5–8 years) role on a SaaS, multi-tenant product**:

| Skill | Where in this project |
|---|---|
| Azure Synapse Analytics: pipelines, Spark notebooks, SQL pools | Modules 6–11 |
| Ingestion, transformation, incremental loading from multiple sources | Modules 7–10 |
| Incremental loads, **CDC**, performance tuning | Modules 8, 13 |
| PostgreSQL, Azure SQL, **Cosmos DB** (relational + NoSQL) | Modules 4, 5, 12 |
| SQL and data modelling | Modules 4, 11 |
| Azure Functions, event-driven / asynchronous processing | Module 12 |
| Monitoring and troubleshooting pipelines | Module 13 |
| Azure security: **Managed Identity, RBAC, Key Vault** | Module 2, used everywhere |
| Delta Lake / Parquet, Microsoft Fabric exposure | Modules 3, 9–11, 16 |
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
| 5 | Azure SQL with CDC, and Cosmos DB (NoSQL modelling) | ⬜ Next |
| 6 | Azure Synapse workspace: Spark pool, serverless SQL, linked services, Git | ⬜ |
| 7 | Synapse pipelines: activities, parameters, metadata-driven ingestion | ⬜ |
| 8 | Incremental loading and CDC: watermarks, change tables, idempotency | ⬜ |
| 9 | Spark notebooks I: PySpark fundamentals and the Bronze layer | ⬜ |
| 10 | Spark notebooks II: Silver layer, data quality, dedup, SCD2, MERGE | ⬜ |
| 11 | Gold layer and data modelling: star schema, serverless SQL views | ⬜ |
| 12 | Event-driven processing: Azure Functions, Cosmos DB change feed | ⬜ |
| 13 | Monitoring, troubleshooting and performance tuning | ⬜ |
| 14 | CI/CD and collaboration: branches, pull requests, GitHub Actions | ⬜ |
| 15 | AI-assisted and agentic engineering, RAG with Azure OpenAI | ⬜ |
| 16 | Microsoft Fabric, end-to-end testing, portfolio and interview prep | ⬜ |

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
│   └── images/                       Diagrams and lab pictures, one folder per module
├── sql/
│   └── postgres/                     Module 4: schemas, lookup tables, core tables, load, RLS, tests
├── scripts/
│   ├── generate_datasets.py          Reproducible data generator (seeded)
│   ├── azure/
│   │   ├── config.sh                 Every Azure resource name, in one place (no secrets)
│   │   ├── 01_foundation.sh          RG, providers, managed identity, Key Vault, roles, secrets
│   │   ├── 02_verify_foundation.sh   Read-only PASS/FAIL checks
│   │   ├── 03_storage_lake.sh        ADLS Gen2 account, layer containers, roles, uploads
│   │   ├── 04_verify_storage.sh      Read-only checks, including tenant ACLs
│   │   ├── 05_postgres.sh            PostgreSQL server, firewall, schema, CSV load
│   │   ├── 06_verify_postgres.sh     Read-only checks, including row-level security
│   │   ├── pg_power.sh               status / start / stop the server (saves money)
│   │   └── lifecycle-policy.json     Cool/delete rules for landing and rejected
│   └── python/
│       ├── check_key_vault.py        Reads a secret with DefaultAzureCredential (never prints it)
│       ├── file_formats_demo.py      CSV vs JSON vs Parquet vs Delta, on your laptop
│       └── requirements.txt
└── tools/
    └── lab-pictures/                 Source of the lab pictures (rendered by CI)
```

Folders for SQL scripts, Synapse artifacts, notebooks, functions and CI/CD workflows are added as each module is completed.

## Data and security

- All data is **fictional**. Tenant names are Microsoft's sample company names; emails use `example.com`.
- No passwords, keys or connection strings are stored here. Services authenticate with **Managed Identities**; unavoidable secrets live in **Azure Key Vault**. `.gitignore` blocks common secret files.

## License

[MIT](LICENSE)
