#!/usr/bin/env bash
# =============================================================================
# config.sh: the ONE place where every Azure name in this project is defined.
#
# Every script in scripts/azure/ starts with:   source "$(dirname "$0")/config.sh"
# so all modules use exactly the same names. Never retype a name by hand in
# Cloud Shell: a typo there is how duplicate resources get created.
#
# Globally unique names (Key Vault, storage, servers...) can be overridden one
# at a time. If ONLY the storage name is taken, edit just that line, e.g.
#   STORAGE="${STORAGE:-stfintrustdevkn7}"
# and commit the change, so every later module uses the same new name.
# Don't change INITIALS after Module 2: that would rename your Key Vault too.
#
# This file contains NAMES ONLY. Never put a password, key or connection
# string in here: secrets live in Azure Key Vault.
# =============================================================================

# shellcheck disable=SC2034  # variables are used by the scripts that source this file
PROJECT="fintrust"
ENV="dev"
INITIALS="${INITIALS:-kn}"              # your initials, set once in Module 2
LOCATION="${LOCATION:-centralindia}"    # one region for everything

# Resource group (Module 2)
RG="rg-${PROJECT}-${ENV}"

# Security (Module 2)
KV="${KV:-kv-${PROJECT}-${ENV}-${INITIALS}}"           # Key Vault (globally unique)
UAMI="id-${PROJECT}-${ENV}-pipelines"                  # user-assigned managed identity
UAMI_T001_READER="id-${PROJECT}-${ENV}-t001-reader"    # tenant-scoped reader (Module 3 ACL demo)
BUDGET="budget-${PROJECT}-monthly"                     # created in the portal

# Data services (later modules)
STORAGE="${STORAGE:-st${PROJECT}${ENV}${INITIALS}}"    # ADLS Gen2 (Module 3, globally unique)
LAKE_CONTAINERS=(landing bronze silver gold rejected)  # one container per lake layer
PG_SERVER="${PG_SERVER:-psql-${PROJECT}-${ENV}-${INITIALS}}"  # PostgreSQL (Module 4)
PG_DB="corebanking"                                    # core-banking database (Module 4)
PG_ADMIN_USER="fintrustadmin"                          # server admin login (password is in Key Vault)
PG_VERSION="${PG_VERSION:-17}"                         # PostgreSQL major version
PG_SKU="${PG_SKU:-Standard_B1ms}"                              # Burstable: cheapest, fine for learning
PG_LOCATION="${PG_LOCATION:-$LOCATION}"                # change only if the region refuses PostgreSQL
SQL_SERVER="${SQL_SERVER:-sql-${PROJECT}-${ENV}-${INITIALS}}"  # Azure SQL server (Module 5)
SQL_DB="sqldb-cards"                                   # Azure SQL database, free tier (Module 5)
SQL_ADMIN_USER="fintrustsqladmin"                      # SQL admin login (password is in Key Vault)
SQL_LOCATION="${SQL_LOCATION:-$LOCATION}"              # change only if the region refuses Azure SQL
COSMOS="${COSMOS:-cosmos-${PROJECT}-${ENV}-${INITIALS}}"  # Cosmos DB, free tier (Module 5)
COSMOS_LOCATION="${COSMOS_LOCATION:-$LOCATION}"        # change only if the region refuses Cosmos DB
COSMOS_DB="payments"                                   # Cosmos DB database (Module 5)
COSMOS_CONTAINER="payment_events"                      # container, partition key /tenantId (Module 5)
SYNAPSE="${SYNAPSE:-syn-${PROJECT}-${ENV}-${INITIALS}}"  # Synapse workspace (Module 6)
SPARK_POOL="spsmall"                                   # Synapse Spark pool (Module 6)
FUNC_APP="${FUNC_APP:-func-${PROJECT}-${ENV}-${INITIALS}}"  # Function app (Module 12)

# Secret names in Key Vault (values are generated, never written in a file)
SECRET_PG_ADMIN="pg-admin-password"
SECRET_SQL_ADMIN="sql-admin-password"

# Tags put on every resource: who owns it, what it's for, who pays.
TAGS=("project=${PROJECT}" "env=${ENV}" "owner=${INITIALS}" "costcenter=learning" "managedBy=cli")
