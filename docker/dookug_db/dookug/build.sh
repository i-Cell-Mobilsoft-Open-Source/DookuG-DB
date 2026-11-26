#!/bin/bash

# ===============================================================================
# Schema MigrationLiquibase Docker Image Builder
# ===============================================================================

set -e

CURRENT_PATH=$(dirname "$0")

. ${CURRENT_PATH}/../../../.env

echo "=== Liquibase Image Build Parameters ==="
echo "Base Liquibase Image:    DOCKER_RUNTIME_LIQUIBASE=${DOCKER_RUNTIME_LIQUIBASE}"
echo "Target Image:            DOCKER_DOOKUG_LIQUIBASE=${DOCKER_DOOKUG_LIQUIBASE}"
echo "=== Building Docker Image ==="

docker compose --env-file ${CURRENT_PATH}/../../../.env -f ${CURRENT_PATH}/docker-compose.yml build --progress=plain
