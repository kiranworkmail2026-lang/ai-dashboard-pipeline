#!/bin/bash

#############################################
# AI Dashboard Pipeline Setup Script
# ============================================
# Initializes the complete data pipeline:
# - ClickHouse
# - PostgreSQL
# - Redis
# - Apache Airflow
# - Apache Superset
# - dbt
#
# Target: Mac Mini (Apple Silicon)
# Prerequisites: Docker, Docker Compose
#############################################

set -e

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Utility functions for colored output
print_header() {
    echo -e "\n${BLUE}===================================================${NC}"
    echo -e "${BLUE}$1${NC}"
    echo -e "${BLUE}===================================================${NC}\n"
}

print_success() {
    echo -e "${GREEN}✓ $1${NC}"
}

print_error() {
    echo -e "${RED}✗ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠ $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ $1${NC}"
}

# ============================================
# Prerequisite Checks
# ============================================

print_header "Checking Prerequisites"

# Check Docker
if ! command -v docker &> /dev/null; then
    print_error "Docker is not installed"
    echo "Please install Docker from: https://www.docker.com/products/docker-desktop"
    exit 1
fi
print_success "Docker is installed: $(docker --version)"

# Check Docker Compose
if ! command -v docker-compose &> /dev/null; then
    print_error "Docker Compose is not installed"
    echo "Please install Docker Compose from: https://docs.docker.com/compose/install/"
    exit 1
fi
print_success "Docker Compose is installed: $(docker-compose --version)"

# Check Docker daemon
if ! docker info &> /dev/null; then
    print_error "Docker daemon is not running"
    echo "Please start Docker Desktop"
    exit 1
fi
print_success "Docker daemon is running"

# ============================================
# Set Project Directory
# ============================================

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

print_info "Project directory: $PROJECT_DIR"

# ============================================
# Create Environment File
# ============================================

print_header "Setting Up Environment"

if [ -f "$PROJECT_DIR/.env" ]; then
    print_warning ".env file already exists"
    read -p "Do you want to overwrite it? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_info "Using existing .env file"
    else
        cp "$PROJECT_DIR/.env" "$PROJECT_DIR/.env.backup"
        print_success "Backed up existing .env to .env.backup"
    fi
else
    print_info "Creating .env file with placeholder values"
    # The .env file should already exist from the project setup
    if [ ! -f "$PROJECT_DIR/.env" ]; then
        print_error ".env file not found"
        exit 1
    fi
fi

# Generate secure credentials if needed
print_info "Generating secure credentials..."

# Generate Fernet key for Airflow
FERNET_KEY=$(python3 -c "from cryptography.fernet import Fernet; print(Fernet.generate_key().decode())" 2>/dev/null || openssl rand -hex 32)
print_info "Generated Fernet key (store this safely)"

# Generate random passwords (using hex to avoid special characters like / + =)
POSTGRES_PASSWORD=$(openssl rand -hex 12)
CLICKHOUSE_PASSWORD=$(openssl rand -hex 12)
AIRFLOW_SECRET=$(openssl rand -hex 16)
SUPERSET_SECRET=$(openssl rand -hex 32)

# Update .env file with generated values using | as sed delimiter
# (avoids conflicts with / or + in passwords)
if [ -f "$PROJECT_DIR/.env" ]; then
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # macOS
        sed -i '' "s|AIRFLOW_FERNET_KEY=.*|AIRFLOW_FERNET_KEY=$FERNET_KEY|" "$PROJECT_DIR/.env"
        sed -i '' "s|POSTGRES_PASSWORD=CHANGE_ME|POSTGRES_PASSWORD=$POSTGRES_PASSWORD|" "$PROJECT_DIR/.env"
        sed -i '' "s|CLICKHOUSE_PASSWORD=CHANGE_ME|CLICKHOUSE_PASSWORD=$CLICKHOUSE_PASSWORD|" "$PROJECT_DIR/.env"
        sed -i '' "s|AIRFLOW_SECRET_KEY=.*|AIRFLOW_SECRET_KEY=$AIRFLOW_SECRET|" "$PROJECT_DIR/.env"
        sed -i '' "s|SUPERSET_SECRET_KEY=.*|SUPERSET_SECRET_KEY=$SUPERSET_SECRET|" "$PROJECT_DIR/.env"
    else
        # Linux
        sed -i "s|AIRFLOW_FERNET_KEY=.*|AIRFLOW_FERNET_KEY=$FERNET_KEY|" "$PROJECT_DIR/.env"
        sed -i "s|POSTGRES_PASSWORD=CHANGE_ME|POSTGRES_PASSWORD=$POSTGRES_PASSWORD|" "$PROJECT_DIR/.env"
        sed -i "s|CLICKHOUSE_PASSWORD=CHANGE_ME|CLICKHOUSE_PASSWORD=$CLICKHOUSE_PASSWORD|" "$PROJECT_DIR/.env"
        sed -i "s|AIRFLOW_SECRET_KEY=.*|AIRFLOW_SECRET_KEY=$AIRFLOW_SECRET|" "$PROJECT_DIR/.env"
        sed -i "s|SUPERSET_SECRET_KEY=.*|SUPERSET_SECRET_KEY=$SUPERSET_SECRET|" "$PROJECT_DIR/.env"
    fi
    print_success "Updated .env with generated credentials"
fi

# ============================================
# Create Required Directories
# ============================================

print_header "Creating Directories"

mkdir -p "$PROJECT_DIR/airflow/logs"
mkdir -p "$PROJECT_DIR/airflow/config"
mkdir -p "$PROJECT_DIR/clickhouse/config"
mkdir -p "$PROJECT_DIR/superset"

print_success "Created required directories"

# ============================================
# Start Docker Containers
# ============================================

print_header "Starting Docker Containers"

cd "$PROJECT_DIR"

print_info "Building and starting services (this may take a few minutes)..."
docker-compose up -d

print_success "Docker containers started"

# ============================================
# Wait for Services to be Healthy
# ============================================

print_header "Waiting for Services to be Healthy"

wait_for_service() {
    local service_name=$1
    local port=$2
    local timeout=120
    local elapsed=0

    print_info "Waiting for $service_name on port $port..."

    while [ $elapsed -lt $timeout ]; do
        if docker run --rm --network pipeline-network curlimages/curl -s "http://$service_name:$port/ping" &> /dev/null || \
           nc -z -w1 "$service_name" "$port" 2>/dev/null; then
            print_success "$service_name is healthy"
            return 0
        fi
        sleep 5
        elapsed=$((elapsed + 5))
        echo -n "."
    done

    print_warning "$service_name did not respond within $timeout seconds"
    return 1
}

# Wait for PostgreSQL
wait_for_service "postgres" "5432" || true

# Wait for ClickHouse
wait_for_service "clickhouse" "8123" || true

# Wait for Redis
wait_for_service "redis" "6379" || true

# Give services extra time to fully initialize
print_info "Giving services time to fully initialize..."
sleep 10

# ============================================
# Initialize Airflow
# ============================================

print_header "Initializing Apache Airflow"

AIRFLOW_ADMIN_USER=${AIRFLOW_ADMIN_USER:-admin}
AIRFLOW_ADMIN_PASSWORD=${AIRFLOW_ADMIN_PASSWORD:-admin}
AIRFLOW_ADMIN_EMAIL=${AIRFLOW_ADMIN_EMAIL:-admin@localhost}

print_info "Creating Airflow admin user..."

docker-compose exec -T airflow-webserver airflow users create \
    --username "$AIRFLOW_ADMIN_USER" \
    --firstname Admin \
    --lastname User \
    --role Admin \
    --email "$AIRFLOW_ADMIN_EMAIL" \
    --password "$AIRFLOW_ADMIN_PASSWORD" 2>/dev/null || print_warning "Airflow user may already exist"

print_success "Airflow initialization complete"

# ============================================
# Initialize Superset
# ============================================

print_header "Initializing Apache Superset"

SUPERSET_USERNAME=${SUPERSET_USERNAME:-admin}
SUPERSET_PASSWORD=${SUPERSET_PASSWORD:-admin}
SUPERSET_EMAIL=${SUPERSET_EMAIL:-admin@superset.local}

print_info "Creating Superset admin user..."

docker-compose exec -T superset superset fab create-admin \
    --username "$SUPERSET_USERNAME" \
    --firstname Admin \
    --lastname User \
    --email "$SUPERSET_EMAIL" \
    --password "$SUPERSET_PASSWORD" 2>/dev/null || print_warning "Superset user may already exist"

print_info "Loading Superset examples..."
docker-compose exec -T superset superset load_examples 2>/dev/null || print_warning "Examples may already be loaded"

print_info "Initializing Superset..."
docker-compose exec -T superset superset init 2>/dev/null || print_warning "Superset may already be initialized"

print_success "Superset initialization complete"

# ============================================
# Display Service Information
# ============================================

print_header "Setup Complete! Service Information"

cat << EOF

${GREEN}========== SERVICE URLS ==========${NC}

${BLUE}ClickHouse:${NC}
  HTTP Interface: http://localhost:8123
  Native Protocol: localhost:9000
  Credentials: clickhouse / $CLICKHOUSE_PASSWORD

${BLUE}PostgreSQL:${NC}
  Host: localhost:5432
  Database: airflow_superset
  User: postgres / $POSTGRES_PASSWORD

${BLUE}Redis:${NC}
  Host: localhost:6379

${BLUE}Apache Airflow:${NC}
  URL: http://localhost:8080
  Username: $AIRFLOW_ADMIN_USER
  Password: $AIRFLOW_ADMIN_PASSWORD
  Note: DAGs run daily at 2 AM UTC

${BLUE}Apache Superset:${NC}
  URL: http://localhost:8088
  Username: $SUPERSET_USERNAME
  Password: $SUPERSET_PASSWORD
  Default Database: ClickHouse Sales Analytics

${GREEN}========== NEXT STEPS ==========${NC}

1. Access Airflow Dashboard:
   - Visit http://localhost:8080
   - Login with your credentials
   - Enable the 'sales_pipeline_daily' DAG
   - View logs and execution history

2. Access Superset Dashboard:
   - Visit http://localhost:8088
   - Login with your credentials
   - Create dashboards from ClickHouse data
   - Configure alerts and scheduled queries

3. Verify ClickHouse:
   - Data should be loaded at http://localhost:8123/play
   - Database: sales_analytics
   - Tables: raw_orders, raw_customers, raw_products, raw_payments

4. Configure dbt (if using dbt CLI locally):
   - Copy profiles.yml to ~/.dbt/profiles.yml
   - Update password with actual ClickHouse password
   - Run: dbt run --profiles-dir ~/.dbt

${YELLOW}========== IMPORTANT ==========${NC}

- Save your credentials in a secure location
- Change default passwords in production
- Review .env file and update CHANGE_ME values
- Back up your .env file

${BLUE}========== USEFUL COMMANDS ==========${NC}

View logs:
  docker-compose logs -f [service-name]

Restart service:
  docker-compose restart [service-name]

Stop all services:
  ./scripts/teardown.sh

Scale Airflow workers:
  docker-compose up -d --scale airflow-worker=3

Check service health:
  docker-compose ps

${NC}
EOF

print_success "Setup script completed successfully!"
