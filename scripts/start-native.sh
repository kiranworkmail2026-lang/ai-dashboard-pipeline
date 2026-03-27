#!/bin/bash
# ============================================================
# Native macOS Start Script - AI Dashboard Pipeline
# Run this after every reboot to start all services
# ============================================================

export PATH="/opt/homebrew/bin:/opt/homebrew/opt/postgresql@15/bin:$PATH"

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VENVS_DIR="$HOME/.venvs"

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log()    { echo -e "${GREEN}[✓]${NC} $1"; }
warn()   { echo -e "${YELLOW}[!]${NC} $1"; }
header() { echo -e "\n${BLUE}==>${NC} $1"; }

# Load .env
set -a
source "$PROJECT_DIR/.env"
set +a

# ─────────────────────────────────────────────
# 1. HOMEBREW SERVICES
# ─────────────────────────────────────────────
header "Starting database services"

brew services start postgresql@15 2>/dev/null && log "PostgreSQL started" || log "PostgreSQL already running"
brew services start redis 2>/dev/null && log "Redis started" || log "Redis already running"

# ClickHouse
if pgrep -f "clickhouse server" > /dev/null 2>&1; then
    log "ClickHouse already running"
else
    mkdir -p /opt/homebrew/var/clickhouse /opt/homebrew/var/log/clickhouse
    nohup /opt/homebrew/bin/clickhouse server \
        -- \
        --path=/opt/homebrew/var/clickhouse \
        --logger.log=/opt/homebrew/var/log/clickhouse/server.log \
        --logger.errorlog=/opt/homebrew/var/log/clickhouse/error.log \
        --tcp_port=9000 \
        --http_port=8123 \
        > /dev/null 2>&1 &
    sleep 4
    log "ClickHouse started (PID: $!)"
fi

# ─────────────────────────────────────────────
# 2. SUPERSET
# ─────────────────────────────────────────────
header "Starting Superset"

export FLASK_APP=superset
export SUPERSET_CONFIG_PATH="$PROJECT_DIR/superset/superset_config.py"
export SQLALCHEMY_DATABASE_URI="postgresql://$(whoami)@localhost:5432/superset"
export SUPERSET_SECRET_KEY="${SUPERSET_SECRET_KEY}"

nohup "$VENVS_DIR/superset/bin/gunicorn" \
    --workers 2 \
    --worker-class gthread \
    --threads 4 \
    --timeout 120 \
    --bind 0.0.0.0:8088 \
    --log-level info \
    --access-logfile "$HOME/airflow/logs/superset-access.log" \
    --error-logfile "$HOME/airflow/logs/superset-error.log" \
    'superset.app:create_app()' \
    > /dev/null 2>&1 &
log "Superset started → http://localhost:8088"

# ─────────────────────────────────────────────
# 3. AIRFLOW
# ─────────────────────────────────────────────
header "Starting Airflow"

export AIRFLOW_HOME="$HOME/airflow"
export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN="postgresql+psycopg2://postgres:hnZ2dIp91DCzZDMD@localhost:5432/airflow"
export AIRFLOW__CORE__EXECUTOR="LocalExecutor"
export AIRFLOW__CORE__FERNET_KEY="${AIRFLOW_FERNET_KEY}"
export AIRFLOW__CORE__SECRET_KEY="${AIRFLOW_SECRET_KEY}"
export AIRFLOW__WEBSERVER__SECRET_KEY="${AIRFLOW_WEBSERVER_SECRET_KEY}"
export AIRFLOW__CORE__LOAD_EXAMPLES="False"
export AIRFLOW__CORE__DAGS_FOLDER="$PROJECT_DIR/airflow/dags"

mkdir -p "$AIRFLOW_HOME/logs"

# Webserver — use waitress (pure-Python WSGI) to avoid macOS fork/SIGSEGV issue with gunicorn
nohup "$VENVS_DIR/airflow/bin/python" -c "
from airflow.www.app import create_app
from waitress import serve
app = create_app()
serve(app, host='0.0.0.0', port=8080, threads=8)
" > "$AIRFLOW_HOME/logs/webserver.log" 2>&1 &
log "Airflow webserver started → http://localhost:8080"

# Scheduler
nohup "$VENVS_DIR/airflow/bin/airflow" scheduler \
    > "$AIRFLOW_HOME/logs/scheduler.log" 2>&1 &
log "Airflow scheduler started"

# ─────────────────────────────────────────────
# DONE
# ─────────────────────────────────────────────
echo ""
echo -e "${GREEN}╔══════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║       All Services Running! 🚀           ║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC} Superset   → http://localhost:8088        ${GREEN}║${NC}"
echo -e "${GREEN}║${NC} Airflow    → http://localhost:8080        ${GREEN}║${NC}"
echo -e "${GREEN}║${NC} ClickHouse → localhost:9000 / :8123       ${GREEN}║${NC}"
echo -e "${GREEN}║${NC} PostgreSQL → localhost:5432               ${GREEN}║${NC}"
echo -e "${GREEN}║${NC} Redis      → localhost:6379               ${GREEN}║${NC}"
echo -e "${GREEN}╠══════════════════════════════════════════╣${NC}"
echo -e "${GREEN}║${NC} Username: admin  Password: admin123!      ${GREEN}║${NC}"
echo -e "${GREEN}╚══════════════════════════════════════════╝${NC}"
echo ""
echo "To stop all services: ./scripts/stop-native.sh"
