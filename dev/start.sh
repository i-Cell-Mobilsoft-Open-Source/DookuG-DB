#!/bin/bash
# ===============================================================================
# Development database initialization script
#
# Main features:
# - Supports Postgres and Oracle for starting a local container.
# - Runs Liquibase migrations.
#
# In the local development environment, no image is built to run Liquibase.
# Instead, the script mounts the XML/SQL files from the local filesystem into
# the Liquibase container. This is better and faster for local development because
# project-specific Liquibase Docker images do not need to be rebuilt when changelog
# files change. On every run, the script uses and applies the latest local files.
#
# ===============================================================================

set -e

# Determine script and project paths and load environment files.
CURRENT_PATH=$(cd "$(dirname "$0")" && pwd)
PROJECT_ROOT=$(cd "${CURRENT_PATH}/.." && pwd)

set -a

# Load local development environment variables
if [[ -f "${CURRENT_PATH}/.env" ]]; then
    . "${CURRENT_PATH}/.env"
fi

set +a

DOCKER_HOST_ADDR="localhost"
NETWORK_ARG="--network=host"

DATABASE_TYPE="${DATABASE_TYPE:-postgres}"
# ===============================================================================
# LOGGING
# ===============================================================================
print_section() {
    echo -e "\n================================================================================"
    echo ">>> $1"
    echo -e "================================================================================\n"
}

# Initializes the Postgres environment: starts the container, waits for it to
# start, and creates the project database and user.
init_postgres() {
    print_section "INITIALIZING POSTGRESQL CONTAINER & DATABASE"
    
    if docker inspect -f '{{.State.Running}}' "${CONTAINER_NAME}" 2>/dev/null | grep -q "true"; then
      echo "Container ${CONTAINER_NAME} is already running, skipping docker compose up."
    else
      echo "Starting local Postgres container..."
      docker compose -f "${CURRENT_PATH}/docker-compose.yaml" up -d postgres --build --force-recreate --remove-orphans
    fi

    echo "Waiting for PostgreSQL to start..."
    until docker exec "${CONTAINER_NAME}" pg_isready -U "postgres" >/dev/null 2>&1; do
      sleep 1
    done
    echo "PostgreSQL is ready!"

    echo "Checking / Creating user role: ${DB_OWNER}..."
    docker exec -e PGPASSWORD="${PGPASSWORD}" "${CONTAINER_NAME}" \
      psql -U "postgres" -d postgres -tc "SELECT 1 FROM pg_roles WHERE rolname='${DB_OWNER}'" \
      | grep -q 1 || \
    docker exec -e PGPASSWORD="${PGPASSWORD}" "${CONTAINER_NAME}" \
      psql -U "postgres" -d postgres -c "CREATE USER \"${DB_OWNER}\" WITH PASSWORD '${DB_OWNER_PASSW}' CREATEROLE;"

    echo "Checking / Creating database: ${DB_NAME}..."
    docker exec -e PGPASSWORD="${PGPASSWORD}" "${CONTAINER_NAME}" \
        psql -U "postgres" -d postgres -tc "SELECT 1 FROM pg_database WHERE datname='${DB_NAME}'" \
        | grep -q 1 || \
    docker exec -e PGPASSWORD="${PGPASSWORD}" "${CONTAINER_NAME}" \
        psql -U "postgres" -d postgres -c "CREATE DATABASE \"${DB_NAME}\" WITH OWNER=\"${DB_OWNER}\" TEMPLATE = 'template0' ENCODING='${ENCODING}' LC_COLLATE = '${LC_COLLATE}' LC_CTYPE = '${LC_CTYPE}';"

    # Connection settings for Liquibase (Postgres)
    JDBC_URL="jdbc:postgresql://${DOCKER_HOST_ADDR}:${LOCAL_PORT}/${DB_NAME}"
    CRESCHEMA_USER="${DB_OWNER}"
    CRESCHEMA_PASS="${DB_OWNER_PASSW}"
}

# Initializes the Oracle environment: starts the XE container, waits for the
# boot process to complete, and configures administrator access.
init_oracle() {
    print_section "INITIALIZING ORACLE XE CONTAINER"
    
    if docker inspect -f '{{.State.Running}}' "${ORACLE_CONTAINER_NAME}" 2>/dev/null | grep -q "true"; then
      echo "Container ${ORACLE_CONTAINER_NAME} is already running, skipping docker compose up."
    else
      echo "Starting local Oracle container..."
      docker compose -f "${CURRENT_PATH}/docker-compose.yaml" up -d oracle --build --force-recreate --remove-orphans
    fi

    echo "Waiting for Oracle DB start... (This might take a few minutes)"
    until docker exec -i "${ORACLE_CONTAINER_NAME}" sqlplus -S sys/${ORACLE_PASSWORD}@localhost:1521/XEPDB1 as sysdba <<< "SELECT 1 FROM DUAL;" 2>/dev/null | grep -q -w "1"; do
      sleep 5
      echo -n "."
    done
    echo -e "\nOracle DB is ready!"

    # Connection settings for Liquibase (Oracle)
    JDBC_URL="jdbc:oracle:thin:@//${DOCKER_HOST_ADDR}:${ORACLE_PORT}/XEPDB1"
    CRESCHEMA_USER="SYSTEM"
    CRESCHEMA_PASS="${ORACLE_PASSWORD}"
}

# Installs the schemas and database tables for the specified schema.
run_install() {

    print_section "1. STEP: Creating database schemas and privileges - Schema: ${SCHEMA_NAME}"
    docker run --rm \
      ${NETWORK_ARG} \
      -v $(pwd)/../docker/dookug_db/dookug_creschema/liquibase:/liquibase/changelog \
      "${LIQUIBASE_IMAGE}" \
      --show-banner=false \
      --url="${JDBC_URL}" \
      --username="${CRESCHEMA_USER}" \
      --password="${CRESCHEMA_PASS}" \
      --changeLogFile="changelog/dookug_creschema-master.xml" \
      --secureParsing=false \
      --database-changelog-lock-table-name=${SCHEMA_NAME}_dbchloglock \
      --database-changelog-table-name=${SCHEMA_NAME}_dbchlog \
      update \
      -Ddookug_schema="${SCHEMA_NAME}" \
      -Ddookug_password="${SCHEMA_PASSWORD}" \
      -Ddookug_service_password="${SCHEMA_SERVICE_PASSWORD}"

    print_section "2. STEP: Schema migration (update) - Schema: ${SCHEMA_NAME}"
    docker run --rm \
      ${NETWORK_ARG} \
      -v $(pwd)/../docker/dookug_db/dookug/liquibase:/liquibase/changelog \
      -v $(pwd)/../docker/common:/liquibase/common \
      "${LIQUIBASE_IMAGE}" \
      --show-banner=false \
      --url="${JDBC_URL}" \
      --username="${SCHEMA_NAME}" \
      --password="${SCHEMA_PASSWORD}" \
      --changeLogFile="changelog/dookug-master.xml" \
      --secureParsing=false \
      update 
}

if [[ "${DATABASE_TYPE}" == "postgres" ]]; then
    init_postgres
elif [[ "${DATABASE_TYPE}" == "oracle" ]]; then
    init_oracle
else
    echo "Unsupported database engine: ${DATABASE_TYPE}"
    exit 1
fi


run_install 


echo "[END] Database setup complete for ${DATABASE_TYPE}."
