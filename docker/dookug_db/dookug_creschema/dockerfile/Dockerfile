ARG LIQUIBASE_INSTALL_DIR
ARG DOCKER_RUNTIME_LIQUIBASE
FROM ${DOCKER_RUNTIME_LIQUIBASE}
ARG DOCKER_RUNTIME_LIQUIBASE

LABEL hu.icellmobilsoft.description="Hardened liquibase base image to apply service specific changelogs."
LABEL hu.icellmobilsoft.base.image="DOCKER_RUNTIME_LIQUIBASE=${DOCKER_RUNTIME_LIQUIBASE}"

ARG LIQUIBASE_INSTALL_DIR

################################################################################
# Copy files
# APP_USER / APP_USER_GROUP / LIQUIBASE_HOME are inherited from the base image.
################################################################################
COPY --chown=${APP_USER}:${APP_USER_GROUP} $LIQUIBASE_INSTALL_DIR $LIQUIBASE_HOME/changelog


################################################################################
# Finalize the image
################################################################################

CMD exec liquibase \
	--url="${JDBC_URL}" \
	--username="${CRESCHEMA_USER}" \
	--password="${CRESCHEMA_PASSWORD}" \
	--changeLogFile="changelog/dookug_creschema-master.xml" \
	--database-changelog-lock-table-name="${SCHEMA}_dbchloglock" \
	--database-changelog-table-name="${SCHEMA}_dbchlog" \
	update \
	-Ddookug_schema="${SCHEMA_NAME}" \
	-Ddookug_password="${SCHEMA_PASSWORD}" \
	-Ddookug_service_password="${SCHEMA_SERVICE_PASSWORD}" \
	-Ddookug_tablespace="${ORACLE_TABLESPACE}"