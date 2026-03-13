#!/bin/bash
#############################################
# End-to-End Pipeline Test Script
# Tests: ClickHouse → dbt → Airflow → Superset
#############################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

PASS=0
FAIL=0
WARN=0

pass() { echo -e "${GREEN}  PASS${NC} $1"; PASS=$((PASS + 1)); }
fail() { echo -e "${RED}  FAIL${NC} $1"; FAIL=$((FAIL + 1)); }
warn() { echo -e "${YELLOW}  WARN${NC} $1"; WARN=$((WARN + 1)); }
info() { echo -e "${BLUE}  INFO${NC} $1"; }
header() { echo -e "\n${CYAN}━━━ $1 ━━━${NC}"; }

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_DIR"

echo -e "${CYAN}"
echo "╔══════════════════════════════════════════╗"
echo "║   AI Dashboard Pipeline - E2E Test       ║"
echo "╚══════════════════════════════════════════╝"
echo -e "${NC}"

########################################
# STEP 0: Fix port conflicts & ensure all containers are up
########################################
header "Step 0: Checking Docker & services"

# Check Docker is running
if ! docker info > /dev/null 2>&1; then
    fail "Docker is not running! Please start Docker Desktop and try again."
    exit 1
fi
pass "Docker daemon is running"

# Check if port 8088 is in use by something other than our container
if lsof -ti :8088 > /dev/null 2>&1; then
    PORT_PID=$(lsof -ti :8088 | head -1)
    PORT_CMD=$(ps -p "$PORT_PID" -o comm= 2>/dev/null || echo "unknown")
    if echo "$PORT_CMD" | grep -qi "docker\|com.docker"; then
        pass "Port 8088 is used by Docker (expected)"
    else
        warn "Port 8088 is used by '$PORT_CMD' (PID $PORT_PID) — Superset may fail to start"
        info "Run: kill $PORT_PID   to free it"
    fi
else
    pass "Port 8088 is free"
fi

# Check containers are running
RUNNING=$(docker compose ps --status running -q 2>/dev/null | wc -l | tr -d ' ')
if [ "$RUNNING" -lt 5 ]; then
    info "Only $RUNNING containers running. Starting services..."
    docker compose up -d 2>&1 | tail -5
    info "Waiting 15s for services to stabilize..."
    sleep 15
else
    pass "$RUNNING containers are running"
fi

########################################
# STEP 1: Check container health
########################################
header "Step 1: Container Health Checks"

check_container() {
    local name=$1
    local status=$(docker inspect --format='{{.State.Status}}' "pipeline-$name" 2>/dev/null)
    local health=$(docker inspect --format='{{if .State.Health}}{{.State.Health.Status}}{{else}}no-healthcheck{{end}}' "pipeline-$name" 2>/dev/null)

    if [ "$status" = "running" ]; then
        if [ "$health" = "healthy" ] || [ "$health" = "no-healthcheck" ]; then
            pass "$name is running ($health)"
        else
            warn "$name is running but $health"
        fi
    elif [ "$status" = "exited" ] && [ "$name" = "airflow-init" ]; then
        local exit_code=$(docker inspect --format='{{.State.ExitCode}}' "pipeline-$name" 2>/dev/null)
        if [ "$exit_code" = "0" ]; then
            pass "$name completed successfully (exit 0)"
        else
            fail "$name exited with code $exit_code"
        fi
    else
        fail "$name status: $status"
    fi
}

for svc in clickhouse postgres redis airflow-init airflow-webserver airflow-scheduler airflow-worker superset superset-worker; do
    check_container "$svc"
done

########################################
# STEP 2: Verify ClickHouse raw data
########################################
header "Step 2: ClickHouse Raw Data Verification"

ch_query() {
    docker exec pipeline-clickhouse clickhouse-client --query "$1" 2>/dev/null
}

# Check database exists
DB_EXISTS=$(ch_query "SELECT count() FROM system.databases WHERE name = 'sales_analytics'" 2>/dev/null || echo "0")
if [ "$DB_EXISTS" = "1" ]; then
    pass "Database 'sales_analytics' exists"
else
    fail "Database 'sales_analytics' not found"
fi

# Check each raw table
for table in raw_customers raw_products raw_orders raw_payments; do
    COUNT=$(ch_query "SELECT count() FROM sales_analytics.$table" 2>/dev/null || echo "ERROR")
    if [ "$COUNT" != "ERROR" ] && [ "$COUNT" -gt 0 ] 2>/dev/null; then
        pass "$table has $COUNT rows"
    else
        fail "$table is empty or missing (result: $COUNT)"
    fi
done

# Show sample data
info "Sample customers:"
ch_query "SELECT customer_id, first_name, last_name, email FROM sales_analytics.raw_customers LIMIT 3 FORMAT Pretty" 2>/dev/null || warn "Could not query customers"

info "Sample orders:"
ch_query "SELECT order_id, order_amount, quantity, status FROM sales_analytics.raw_orders LIMIT 3 FORMAT Pretty" 2>/dev/null || warn "Could not query orders"

########################################
# STEP 3: Test dbt connection & run models
########################################
header "Step 3: dbt Models (run inside Airflow worker)"

info "Testing dbt connection to ClickHouse..."
DBT_DEBUG=$(docker exec -e CLICKHOUSE_PASSWORD="${CLICKHOUSE_PASSWORD:-cTafTsohfrwfxdh6}" pipeline-airflow-worker bash -c "
    cd /dbt/sales_analytics && \
    dbt debug --profiles-dir /home/airflow/.dbt --project-dir /dbt/sales_analytics 2>&1
" 2>&1)

if echo "$DBT_DEBUG" | grep -q "All checks passed"; then
    pass "dbt debug - all checks passed"
else
    echo "$DBT_DEBUG" | tail -20
    fail "dbt debug failed (see output above)"
fi

info "Running dbt models (staging + marts)..."
DBT_RUN=$(docker exec -e CLICKHOUSE_PASSWORD="${CLICKHOUSE_PASSWORD:-cTafTsohfrwfxdh6}" pipeline-airflow-worker bash -c "
    cd /dbt/sales_analytics && \
    dbt run --profiles-dir /home/airflow/.dbt --project-dir /dbt/sales_analytics 2>&1
" 2>&1)

echo "$DBT_RUN" | tail -20

if echo "$DBT_RUN" | grep -q "Completed successfully"; then
    MODELS_OK=$(echo "$DBT_RUN" | grep -oP '\d+ of \d+ OK' | head -1)
    pass "dbt run completed ($MODELS_OK)"
else
    fail "dbt run failed (see output above)"
fi

# Verify dbt-created tables exist
header "Step 4: Verify dbt Output Tables"

for table in stg_orders stg_customers stg_products fct_sales dim_customers dim_products; do
    COUNT=$(ch_query "SELECT count() FROM sales_analytics.$table" 2>/dev/null || echo "ERROR")
    if [ "$COUNT" != "ERROR" ] && [ "$COUNT" -gt 0 ] 2>/dev/null; then
        pass "$table has $COUNT rows"
    elif [ "$COUNT" = "0" ]; then
        warn "$table exists but is empty"
    else
        fail "$table not found (dbt model may have failed)"
    fi
done

# Show mart data
info "Fact Sales sample:"
ch_query "SELECT customer_name, product_name, total_revenue, profit, order_status FROM sales_analytics.fct_sales LIMIT 5 FORMAT Pretty" 2>/dev/null || warn "Could not query fct_sales"

info "Customer Dimensions:"
ch_query "SELECT full_name, total_orders, lifetime_value, avg_order_value FROM sales_analytics.dim_customers LIMIT 5 FORMAT Pretty" 2>/dev/null || warn "Could not query dim_customers"

info "Product Dimensions:"
ch_query "SELECT product_name, units_sold, total_revenue, total_profit FROM sales_analytics.dim_products LIMIT 5 FORMAT Pretty" 2>/dev/null || warn "Could not query dim_products"

########################################
# STEP 5: Run dbt tests
########################################
header "Step 5: dbt Tests"

info "Running dbt tests..."
DBT_TEST=$(docker exec -e CLICKHOUSE_PASSWORD="${CLICKHOUSE_PASSWORD:-cTafTsohfrwfxdh6}" pipeline-airflow-worker bash -c "
    cd /dbt/sales_analytics && \
    dbt test --profiles-dir /home/airflow/.dbt --project-dir /dbt/sales_analytics 2>&1
" 2>&1)

echo "$DBT_TEST" | tail -15

if echo "$DBT_TEST" | grep -q "Completed successfully"; then
    pass "dbt tests passed"
else
    warn "Some dbt tests may have failed (check output above)"
fi

########################################
# STEP 6: Check Airflow
########################################
header "Step 6: Airflow DAG Verification"

# Check if DAG is loaded
DAG_LIST=$(docker exec pipeline-airflow-webserver airflow dags list 2>/dev/null || echo "ERROR")
if echo "$DAG_LIST" | grep -q "sales_pipeline_daily"; then
    pass "DAG 'sales_pipeline_daily' is loaded"
else
    fail "DAG 'sales_pipeline_daily' not found"
    info "Available DAGs:"
    echo "$DAG_LIST" | head -10
fi

# Check Airflow webserver health
AIRFLOW_HEALTH=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8080/health 2>/dev/null || echo "000")
if [ "$AIRFLOW_HEALTH" = "200" ]; then
    pass "Airflow webserver is healthy (HTTP 200)"
else
    warn "Airflow webserver returned HTTP $AIRFLOW_HEALTH"
fi

########################################
# STEP 7: Check Superset
########################################
header "Step 7: Superset Verification"

SUPERSET_HEALTH=$(curl -s -o /dev/null -w "%{http_code}" http://localhost:8088/health 2>/dev/null || echo "000")
if [ "$SUPERSET_HEALTH" = "200" ]; then
    pass "Superset is healthy (HTTP 200)"
elif [ "$SUPERSET_HEALTH" = "000" ]; then
    warn "Superset not reachable (may still be starting — takes 2-3 min)"
else
    warn "Superset returned HTTP $SUPERSET_HEALTH"
fi

########################################
# STEP 8: End-to-end query test
########################################
header "Step 8: End-to-End Business Query Test"

info "Running business analytics queries on mart tables..."

# Total revenue
TOTAL_REV=$(ch_query "SELECT round(sum(total_revenue), 2) FROM sales_analytics.fct_sales WHERE order_status = 'completed'" 2>/dev/null || echo "ERROR")
if [ "$TOTAL_REV" != "ERROR" ] && [ "$TOTAL_REV" != "0" ]; then
    pass "Total completed revenue: \$$TOTAL_REV"
else
    fail "Could not calculate total revenue"
fi

# Top customer
TOP_CUST=$(ch_query "SELECT full_name FROM sales_analytics.dim_customers ORDER BY lifetime_value DESC LIMIT 1" 2>/dev/null || echo "ERROR")
if [ "$TOP_CUST" != "ERROR" ]; then
    pass "Top customer by LTV: $TOP_CUST"
else
    warn "Could not determine top customer"
fi

# Top product
TOP_PROD=$(ch_query "SELECT product_name FROM sales_analytics.dim_products ORDER BY total_revenue DESC LIMIT 1" 2>/dev/null || echo "ERROR")
if [ "$TOP_PROD" != "ERROR" ]; then
    pass "Top product by revenue: $TOP_PROD"
else
    warn "Could not determine top product"
fi

# Avg profit margin
AVG_MARGIN=$(ch_query "SELECT round(avg(profit_margin_pct), 1) FROM sales_analytics.fct_sales WHERE order_status = 'completed'" 2>/dev/null || echo "ERROR")
if [ "$AVG_MARGIN" != "ERROR" ]; then
    pass "Average profit margin: ${AVG_MARGIN}%"
else
    warn "Could not calculate avg margin"
fi

########################################
# SUMMARY
########################################
echo ""
echo -e "${CYAN}╔══════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║           TEST RESULTS SUMMARY           ║${NC}"
echo -e "${CYAN}╠══════════════════════════════════════════╣${NC}"
echo -e "${CYAN}║${NC}  ${GREEN}PASSED: $PASS${NC}"
echo -e "${CYAN}║${NC}  ${RED}FAILED: $FAIL${NC}"
echo -e "${CYAN}║${NC}  ${YELLOW}WARNINGS: $WARN${NC}"
echo -e "${CYAN}╠══════════════════════════════════════════╣${NC}"

if [ $FAIL -eq 0 ]; then
    echo -e "${CYAN}║${NC}  ${GREEN}Pipeline is working end-to-end!${NC}"
else
    echo -e "${CYAN}║${NC}  ${RED}Some tests failed — check output above${NC}"
fi

echo -e "${CYAN}╠══════════════════════════════════════════╣${NC}"
echo -e "${CYAN}║${NC}  ${BLUE}Service URLs:${NC}"
echo -e "${CYAN}║${NC}    Airflow:    http://localhost:8080"
echo -e "${CYAN}║${NC}    Superset:   http://localhost:8088"
echo -e "${CYAN}║${NC}    ClickHouse: http://localhost:8123/play"
echo -e "${CYAN}║${NC}    Login:      admin / admin123!"
echo -e "${CYAN}╚══════════════════════════════════════════╝${NC}"
