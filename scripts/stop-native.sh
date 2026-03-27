#!/bin/bash
# ============================================================
# Native macOS Stop Script - AI Dashboard Pipeline
# ============================================================

export PATH="/opt/homebrew/bin:/opt/homebrew/opt/postgresql@15/bin:$PATH"
GREEN='\033[0;32m'; BLUE='\033[0;34m'; NC='\033[0m'
log()    { echo -e "${GREEN}[✓]${NC} $1"; }
header() { echo -e "\n${BLUE}==>${NC} $1"; }

header "Stopping application services"
pkill -f "superset.app:create_app" 2>/dev/null && log "Superset stopped" || log "Superset was not running"
pkill -f "airflow webserver"       2>/dev/null && log "Airflow webserver stopped" || log "Airflow webserver was not running"
pkill -f "airflow scheduler"       2>/dev/null && log "Airflow scheduler stopped" || log "Airflow scheduler was not running"
pkill -f "clickhouse server"       2>/dev/null && log "ClickHouse stopped" || log "ClickHouse was not running"

header "Stopping database services"
brew services stop redis           2>/dev/null && log "Redis stopped"
brew services stop postgresql@15   2>/dev/null && log "PostgreSQL stopped"

echo -e "\n${GREEN}All services stopped.${NC}"
