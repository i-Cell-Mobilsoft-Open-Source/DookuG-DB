# ===============================================================================
# Development database initialization script (PowerShell)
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

$ErrorActionPreference = "Stop"

$CURRENT_PATH = $PSScriptRoot
$PROJECT_ROOT = (Resolve-Path "$CURRENT_PATH\..").Path

# Load environment variables
$envFiles = @("$CURRENT_PATH\.env")
foreach ($file in $envFiles) {
    if (Test-Path $file) {
        Get-Content $file | ForEach-Object {
            if ($_ -match "^\s*([^#\s][^=]*?)\s*=\s*(.*)$") {
                $key = $matches[1].Trim()
                $value = $matches[2].Trim()
                # Remove quotes if they exist around the value
                if ($value.StartsWith('"') -and $value.EndsWith('"')) {
                    $value = $value.Substring(1, $value.Length - 2)
                }
                # Handle ${VAR} substitutions in the value (basic)
                if ($value -match '\$\{([^}]+)\}') {
                    $envVar = $matches[1]
                    $envVal = [System.Environment]::GetEnvironmentVariable($envVar)
                    if ($envVal) {
                        $value = $value -replace "\$\{$envVar\}", $envVal
                    }
                }
                [System.Environment]::SetEnvironmentVariable($key, $value)
            }
        }
    }
}

$TARGET_ENGINE = if ([string]::IsNullOrWhiteSpace($env:DATABASE_TYPE)) { "postgres" } else { $env:DATABASE_TYPE }

# On Windows, Docker Desktop reaches the host at host.docker.internal.
$DOCKER_HOST_ADDR = "host.docker.internal"

# ===============================================================================
# LOGGING
# ===============================================================================
function Print-Section {
    param ([string]$title)
    Write-Host ""
    Write-Host "================================================================================"
    Write-Host ">>> $title"
    Write-Host "================================================================================"
    Write-Host ""
}

# Initializes the Postgres environment: starts the container, waits for it to
# become ready, and creates the project database and user.
function Init-Postgres {
    Print-Section "INITIALIZING POSTGRESQL CONTAINER & DATABASE"
    
    $isContainerRunning = docker inspect -f '{{.State.Running}}' "$env:CONTAINER_NAME" 2>$null
    if ($isContainerRunning -match "true") {
        Write-Host "Container $env:CONTAINER_NAME is already running, skipping docker compose up."
    } else {
        Write-Host "Starting local Postgres container..."
        docker compose -f "$CURRENT_PATH\docker-compose.yaml" up -d postgres --build --force-recreate --remove-orphans
    }

    Write-Host "Waiting for PostgreSQL to start..."
    while ($true) {
        docker exec "$env:CONTAINER_NAME" pg_isready -U postgres *> $null 2>&1
        if ($LASTEXITCODE -eq 0) { break }
        Start-Sleep -Seconds 1
    }
    Write-Host "PostgreSQL is ready!"

    Write-Host "Checking / Creating user role: $env:DB_OWNER..."

    $result = docker exec -e PGPASSWORD="$env:PGPASSWORD" "$env:CONTAINER_NAME" `
        psql -U postgres -d postgres -tc "SELECT 1 FROM pg_roles WHERE rolname='$env:DB_OWNER'"

    if (-not ($result -match "1")) {
        docker exec -e PGPASSWORD="$env:PGPASSWORD" "$env:CONTAINER_NAME" `
            psql -U postgres -d postgres -c "CREATE USER `"$env:DB_OWNER`" WITH PASSWORD '$env:DB_OWNER_PASSW' CREATEROLE;"
    }

    Write-Host "Checking / Creating database: $env:DB_NAME..."
    $result = docker exec -e PGPASSWORD="$env:PGPASSWORD" "$env:CONTAINER_NAME" `
        psql -U postgres -d postgres -tc "SELECT 1 FROM pg_database WHERE datname='$env:DB_NAME'"

    if (-not ($result -match "1")) {
        docker exec -e PGPASSWORD="$env:PGPASSWORD" "$env:CONTAINER_NAME" `
            psql -U postgres -d postgres -c "CREATE DATABASE `"$env:DB_NAME`" WITH OWNER=`"$env:DB_OWNER`" TEMPLATE='template0' ENCODING='$env:ENCODING' LC_COLLATE='$env:LC_COLLATE' LC_CTYPE='$env:LC_CTYPE';"
    }

    $script:JDBC_URL = "jdbc:postgresql://${DOCKER_HOST_ADDR}:$env:LOCAL_PORT/$env:DB_NAME"
    $script:CRESCHEMA_USER = $env:DB_OWNER
    $script:CRESCHEMA_PASS = $env:DB_OWNER_PASSW
}

# Initializes the Oracle environment: starts the XE container, waits for the
# boot process to complete, and configures administrator access.
function Init-Oracle {
    Print-Section "INITIALIZING ORACLE XE CONTAINER"
    
    $isContainerRunning = docker inspect -f '{{.State.Running}}' "$env:ORACLE_CONTAINER_NAME" 2>$null
    if ($isContainerRunning -match "true") {
        Write-Host "Container $env:ORACLE_CONTAINER_NAME is already running, skipping docker compose up."
    } else {
        Write-Host "Starting local Oracle container..."
        docker compose -f "$CURRENT_PATH\docker-compose.yaml" up -d oracle --build --force-recreate --remove-orphans
    }

    Write-Host "Waiting for Oracle DB start... (This might take a few minutes)"
    while ($true) {
        $sqlResult = "SELECT 1 FROM DUAL;" | docker exec -i "$env:ORACLE_CONTAINER_NAME" sqlplus -S "sys/$env:ORACLE_PASSWORD@localhost:1521/XEPDB1 as sysdba" 2>&1
        if ($sqlResult -match "1") { break }
        Write-Host -NoNewline "."
        Start-Sleep -Seconds 5
    }
    Write-Host "`nOracle DB is ready!"

    $script:JDBC_URL = "jdbc:oracle:thin:@//${DOCKER_HOST_ADDR}:$env:ORACLE_PORT/XEPDB1"
    $script:CRESCHEMA_USER = "SYSTEM"
    $script:CRESCHEMA_PASS = $env:ORACLE_PASSWORD
}

# Installs the database schema and tables.
# First creates the schema and privileges (creschema), then the project-specific tables.
function Run-Install {
    $SCHEMA_NAME = $env:SCHEMA_NAME
    $SCHEMA_PASSW = $env:SCHEMA_PASSWORD
    $SCHEMA_SERVICE_PASSW = $env:SCHEMA_SERVICE_PASSWORD

    Print-Section "1. STEP: Creating database schemas and privileges - Schema: $SCHEMA_NAME"

    docker run --rm `
        -v "${PROJECT_ROOT}/docker/dookug_db/dookug_creschema/liquibase:/liquibase/changelog" `
        "$env:LIQUIBASE_IMAGE" `
        --show-banner=false `
        "--url=$JDBC_URL" `
        "--username=$CRESCHEMA_USER" `
        "--password=$CRESCHEMA_PASS" `
        --changeLogFile=changelog/dookug_creschema-master.xml `
        --secureParsing=false `
        "--database-changelog-lock-table-name=${SCHEMA_NAME}_dbchloglock" `
        "--database-changelog-table-name=${SCHEMA_NAME}_dbchlog" `
        update `
        "-Ddookug_schema=$SCHEMA_NAME" `
        "-Ddookug_password=$SCHEMA_PASSW" `
        "-Ddookug_service_password=$SCHEMA_SERVICE_PASSW"
    if ($LASTEXITCODE -ne 0) { throw "creschema step failed" }

    Print-Section "2. STEP: Schema migration (update) - Schema: $SCHEMA_NAME"

    docker run --rm `
        -v "${PROJECT_ROOT}/docker/dookug_db/dookug/liquibase:/liquibase/changelog" `
        -v "${PROJECT_ROOT}/docker/common:/liquibase/common" `
        "$env:LIQUIBASE_IMAGE" `
        --show-banner=false `
        "--url=$JDBC_URL" `
        "--username=$SCHEMA_NAME" `
        "--password=$SCHEMA_PASSW" `
        --changeLogFile=changelog/dookug-master.xml `
        --secureParsing=false `
        update
    if ($LASTEXITCODE -ne 0) { throw "schema migration step failed" }
}

# ===============================================================================
# MAIN EXECUTION
# ===============================================================================

if ($TARGET_ENGINE -eq "postgres") {
    Init-Postgres
} elseif ($TARGET_ENGINE -eq "oracle") {
    Init-Oracle
} else {
    Write-Host "Unsupported database engine: $TARGET_ENGINE"
    exit 1
}

Run-Install

Write-Host "[END] Database setup complete for $TARGET_ENGINE."