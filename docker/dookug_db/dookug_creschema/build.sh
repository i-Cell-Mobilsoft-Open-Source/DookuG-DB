#!/bin/bash

# ===============================================================================
# Schema Creation (Creschema) Liquibase Docker Image Builder
# ===============================================================================

set -e

CURRENT_PATH=$(dirname "$0")

. ${CURRENT_PATH}/../../../.env

echo "=== Liquibase Creschema Image Build Parameters ==="
echo "Base Liquibase Image:              DOCKER_RUNTIME_LIQUIBASE=${DOCKER_RUNTIME_LIQUIBASE}"
echo "Target Creschema Image:            DOCKER_DOOKUG_CRESCHEMA_LIQUIBASE=${DOCKER_DOOKUG_CRESCHEMA_LIQUIBASE}"
echo "=== Building Docker Image ==="

# Docker image build 
docker compose --env-file ${CURRENT_PATH}/../../../.env -f ${CURRENT_PATH}/docker-compose.yml build --progress=plain
