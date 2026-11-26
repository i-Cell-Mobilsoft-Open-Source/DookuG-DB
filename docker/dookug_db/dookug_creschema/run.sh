#!/bin/bash
set -e
. $(pwd)/../../../.env
. $(pwd)/.env

DOCKER_HOST_ADDR="localhost"
NETWORK_ARG="--network=host"

docker run  --rm \
      ${NETWORK_ARG} \
      "${DOCKER_DOOKUG_CRESCHEMA_LIQUIBASE}" \
      --url="${JDBC_URL}" \
      --username="${CRESCHEMA_USER}" \
      --password="${CRESCHEMA_PASSWORD}" \
      --changeLogFile="changelog/dookug_creschema-master.xml" \
      --database-changelog-lock-table-name=${SCHEMA_NAME}_dbchloglock \
      --database-changelog-table-name=${SCHEMA_NAME}_dbchlog \
      update \
      -Ddookug_schema="${SCHEMA_NAME}" \
      -Ddookug_password="${SCHEMA_PASSWORD}" \
      -Ddookug_service_password="${SCHEMA_SERVICE_PASSWORD}" \
      -Ddookug_tablespace="${ORACLE_TABLESPACE}"