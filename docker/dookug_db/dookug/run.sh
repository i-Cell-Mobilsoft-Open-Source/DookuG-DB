#!/bin/bash
set -e
. $(pwd)/../../../.env
. $(pwd)/.env


DOCKER_HOST_ADDR="localhost"
NETWORK_ARG="--network=host"

docker run --rm \
    ${NETWORK_ARG} \
    "${DOCKER_DOOKUG_LIQUIBASE}" \
    --url="${JDBC_URL}" \
    --username="${SCHEMA_NAME}" \
    --password="${SCHEMA_PASSWORD}" \
    --changeLogFile="changelog/dookug-master.xml" \
    --secureParsing=false \
    update 
