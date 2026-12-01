#!/usr/bin/env bash
# =============================================================================
# config.sh: the ONE place where every Azure name in this project is defined.
#
# Every script in scripts/azure/ starts with:   source "$(dirname "$0")/config.sh"
# so all modules use exactly the same names. Never retype a name by hand in
# Cloud Shell: a typo there is how duplicate resources get created.
#
# If a globally unique name (storage, Key Vault, servers...) is already taken,
# change INITIALS (for example to kn7) and re-run. Nothing else needs editing.
#
# This file contains NAMES ONLY. Never put a password, key or connection
# string in here: secrets live in Azure Key Vault.
# =============================================================================

# shellcheck disable=SC2034  # variables are used by the scripts that source this file
PROJECT="fintrust"
ENV="dev"
INITIALS="${INITIALS:-kn}"              # your initials; override: INITIALS=kn7 bash ...
LOCATION="${LOCATION:-centralindia}"    # one region for everything

# Resource group (Module 2)
RG="rg-${PROJECT}-${ENV}"

# Security (Module 2)
KV="kv-${PROJECT}-${ENV}-${INITIALS}"                  # Key Vault (globally unique)
UAMI="id-${PROJECT}-${ENV}-pipelines"                  # user-assigned managed identity
BUDGET="budget-${PROJECT}-monthly"                     # created in the portal

# Data services (later modules)
STORAGE="st${PROJECT}${ENV}${INITIALS}"                # ADLS Gen2 (Module 3)
PG_SERVER="psql-${PROJECT}-${ENV}-${INITIALS}"         # PostgreSQL (Module 4)
SQL_SERVER="sql-${PROJECT}-${ENV}-${INITIALS}"         # Azure SQL server (Module 5)
SQL_DB="sqldb-cards"                                   # Azure SQL database (Module 5)
COSMOS="cosmos-${PROJECT}-${ENV}-${INITIALS}"          # Cosmos DB (Module 5)
SYNAPSE="syn-${PROJECT}-${ENV}-${INITIALS}"            # Synapse workspace (Module 6)
SPARK_POOL="spsmall"                                   # Synapse Spark pool (Module 6)
FUNC_APP="func-${PROJECT}-${ENV}-${INITIALS}"          # Function app (Module 12)

# Secret names in Key Vault (values are generated, never written in a file)
SECRET_PG_ADMIN="pg-admin-password"
SECRET_SQL_ADMIN="sql-admin-password"

# Tags put on every resource: who owns it, what it's for, who pays.
TAGS=("project=${PROJECT}" "env=${ENV}" "owner=${INITIALS}" "costcenter=learning" "managedBy=cli")
