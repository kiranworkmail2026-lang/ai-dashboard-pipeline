#!/bin/bash
# ============================================================
# Native macOS Setup Script - AI Dashboard Pipeline
# Replaces Docker setup with native Homebrew + Python installs
# ============================================================

set -e

# Ensure Homebrew binaries are on PATH
export PATH="/opt/homebrew/bin:/opt/homebrew/opt/postgresql@15/bin:$PATH"

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VENVS_DIR="$HOME/.venvs"
DBT_DIR="$HOME/.dbt"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

log()    { echo -e "${GREEN}[✓]${NC} $1"; }
warn()   { echo -e "${YELLOW}[!]${NC} $1"; }
error()  { echo -e "${RED}[✗]${NC} $1"; exit 1; }
header() { echo -e "\n${BLUE}==>${NC} $1"; }

# Load .env
set -a
source "$PROJECT_DIR/.env"
set +a

# ─────────────────────────────────────────────
# 1. PREREQUISITES CHECK
# ─────────────────────────────────────────────
header "Checking prerequisites"

command -v brew >/dev/null 2>&1 || error "Homebrew not found. Install from https://brew.sh"
log "Homebrew found"

command -v python3 >/dev/null 2>&1 || error "Python3 not found"
log "Python3 found: $(python3 --version)"

# ─────────────────────────────────────────────
# 2. START HOMEBREW SERVICES
# ─────────────────────────────────────────────
header "Starting Homebrew services"

# PostgreSQL
if ! brew services list | grep "postgresql@15" | grep -q "started"; then
    brew services start postgresql@15
    sleep 2
fi
log "PostgreSQL started"

# Redis
if ! brew services list | grep "redis" | grep -q "started"; then
    brew services start redis
    sleep 1
fi
log "Redis started"

# ClickHouse (runs as background process, not brew service)
if ! pgrep -f "clickhouse server" > /dev/null 2>&1; then
    mkdir -p /opt/homebrew/var/clickhouse /opt/homebrew/var/log/clickhouse
    nohup /opt/homebrew/bin/clickhouse server \
        -- \
        --path=/opt/homebrew/var/clickhouse \
        --logger.log=/opt/homebrew/var/log/clickhouse/server.log \
        --logger.errorlog=/opt/homebrew/var/log/clickhouse/error.log \
        --tcp_port=9000 \
        --http_port=8123 \
        > /dev/null 2>&1 &
    sleep 5
fi
# Verify ClickHouse is responding (use default user, no password for native install)
for i in $(seq 1 5); do
    CLICKHOUSE_PASSWORD="" /opt/homebrew/bin/clickhouse client --user=default --query "SELECT 1" > /dev/null 2>&1 && break
    sleep 2
done
CLICKHOUSE_PASSWORD="" /opt/homebrew/bin/clickhouse client --user=default --query "SELECT 1" > /dev/null 2>&1 || error "ClickHouse failed to start"
log "ClickHouse started"

# ─────────────────────────────────────────────
# 3. POSTGRESQL SETUP
# ─────────────────────────────────────────────
header "Setting up PostgreSQL databases"

PSQL="/opt/homebrew/opt/postgresql@15/bin/psql"
CREATEDB="/opt/homebrew/opt/postgresql@15/bin/createdb"

# Create airflow database
$PSQL -U "$(whoami)" -tc "SELECT 1 FROM pg_database WHERE datname='airflow'" postgres | grep -q 1 || \
    $CREATEDB -U "$(whoami)" airflow && log "Created 'airflow' database" || log "'airflow' database already exists"

# Create superset database
$PSQL -U "$(whoami)" -tc "SELECT 1 FROM pg_database WHERE datname='superset'" postgres | grep -q 1 || \
    $CREATEDB -U "$(whoami)" superset && log "Created 'superset' database" || log "'superset' database already exists"

# ─────────────────────────────────────────────
# 4. CLICKHOUSE SCHEMA INIT
# ─────────────────────────────────────────────
header "Initialising ClickHouse schema"

# Native ClickHouse uses default user with no password
CLICKHOUSE_PASSWORD="" /opt/homebrew/bin/clickhouse client \
    --user=default \
    --multiquery < "$PROJECT_DIR/clickhouse/config/init.sql" 2>/dev/null || \
    warn "ClickHouse init SQL had warnings (likely already initialised)"
log "ClickHouse schema ready (sales_analytics)"

# ─────────────────────────────────────────────
# 5. DBT PROFILES
# ─────────────────────────────────────────────
header "Setting up dbt"

mkdir -p "$DBT_DIR"
cp "$PROJECT_DIR/dbt/sales_analytics/profiles.yml" "$DBT_DIR/profiles.yml"
log "dbt profiles.yml copied to ~/.dbt/"

# ─────────────────────────────────────────────
# 6. SUPERSET INIT
# ─────────────────────────────────────────────
header "Initialising Superset"

SUPERSET_BIN="$VENVS_DIR/superset/bin/superset"
SUPERSET_PYTHON="$VENVS_DIR/superset/bin/python"

# Set SUPERSET env vars
export FLASK_APP=superset
export SUPERSET_CONFIG_PATH="$PROJECT_DIR/superset/superset_config.py"
export SQLALCHEMY_DATABASE_URI="postgresql://$(whoami)@localhost:5432/superset"

$SUPERSET_BIN db upgrade
log "Superset DB upgraded"

$SUPERSET_BIN fab create-admin \
    --username "${SUPERSET_USERNAME:-admin}" \
    --firstname Admin \
    --lastname User \
    --email "${SUPERSET_EMAIL:-admin@superset.local}" \
    --password "${SUPERSET_PASSWORD:-admin123!}" 2>/dev/null || warn "Superset admin user already exists"
log "Superset admin user ready"

$SUPERSET_BIN init
log "Superset initialised"

# ─────────────────────────────────────────────
# 7. AIRFLOW INIT
# ─────────────────────────────────────────────
header "Initialising Airflow"

AIRFLOW_BIN="$VENVS_DIR/airflow/bin/airflow"
export AIRFLOW_HOME="$HOME/airflow"
export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN="postgresql+psycopg2://$(whoami)@localhost:5432/airflow"
export AIRFLOW__CORE__EXECUTOR="LocalExecutor"
export AIRFLOW__CORE__FERNET_KEY="${AIRFLOW_FERNET_KEY}"
export AIRFLOW__CORE__SECRET_KEY="${AIRFLOW_SECRET_KEY}"
export AIRFLOW__WEBSERVER__SECRET_KEY="${AIRFLOW_WEBSERVER_SECRET_KEY}"
export AIRFLOW__CORE__LOAD_EXAMPLES="False"
export AIRFLOW__CORE__DAGS_FOLDER="$PROJECT_DIR/airflow/dags"

mkdir -p "$AIRFLOW_HOME/logs" "$AIRFLOW_HOME/dags"

$AIRFLOW_BIN db migrate
log "Airflow DB migrated"

$AIRFLOW_BIN users create \
    --username "${AIRFLOW_ADMIN_USER:-admin}" \
    --password "${AIRFLOW_ADMIN_PASSWORD:-admin123!}" \
    --firstname Admin \
    --lastname User \
    --role Admin \
    --email "${AIRFLOW_ADMIN_EMAIL:-admin@localhost}" 2>/dev/null || warn "Airflow admin user already exists"
log "Airflow admin user ready"

# ─────────────────────────────────────────────
# DONE
# ─────────────────────────────────────────────
echo ""
echo -e "${GREEN}╔══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║       Setup Complete! 🎉                 ║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC} Run: ./scripts/start-native.sh            ${GREEN}║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC} Superset  → http://localhost:8088         ${GREEN}║${NC}"
echo -e "${GREEN}║${NC} Airflow   → http://localhost:8080         ${GREEN}║${NC}"
echo -e "${GREEN}║${NC} ClickHouse→ localhost:9000                ${GREEN}║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC} Username: admin                           ${GREEN}║${NC}"
echo -e "${GREEN}║${NC} Password: admin123!                       ${GREEN}║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════╝${NC}"
