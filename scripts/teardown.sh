#!/bin/bash

#############################################
# AI Dashboard Pipeline Teardown Script
# ============================================
# Cleanly stops and optionally removes all
# services, containers, volumes, and data.
#
# WARNING: Running with --full will delete
# all data. Use with caution!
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
# Parse Arguments
# ============================================

FULL_CLEANUP=false

if [ "$1" == "--full" ] || [ "$1" == "-f" ]; then
    FULL_CLEANUP=true
fi

# ============================================
# Set Project Directory
# ============================================

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

print_info "Project directory: $PROJECT_DIR"

# ============================================
# Confirm Before Proceeding
# ============================================

print_header "Teardown Confirmation"

if [ "$FULL_CLEANUP" == true ]; then
    print_warning "FULL CLEANUP MODE ENABLED"
    echo -e "${RED}This will:${NC}"
    echo "  - Stop all containers"
    echo "  - Remove all containers"
    echo "  - Remove all volumes (DATA LOSS!)"
    echo "  - Delete databases"
    echo ""
    read -p "Type 'DELETE ALL' to confirm (or press Enter to cancel): " confirmation
    if [ "$confirmation" != "DELETE ALL" ]; then
        print_info "Teardown cancelled"
        exit 0
    fi
else
    print_info "This will stop all services but preserve data"
    read -p "Continue? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_info "Teardown cancelled"
        exit 0
    fi
fi

# ============================================
# Stop Services
# ============================================

print_header "Stopping Services"

cd "$PROJECT_DIR"

if docker-compose ps | grep -q "Up"; then
    print_info "Stopping containers..."
    docker-compose down
    print_success "Containers stopped"
else
    print_info "No running containers found"
fi

# ============================================
# Remove Containers (Optional)
# ============================================

if [ "$FULL_CLEANUP" == true ]; then
    print_header "Removing Containers and Networks"

    print_info "Removing containers..."
    docker-compose rm -f 2>/dev/null || true
    print_success "Containers removed"

    print_info "Removing volumes..."
    docker volume prune -f --filter "label!=keep" 2>/dev/null || true

    print_info "Checking for pipeline-network..."
    if docker network ls | grep -q pipeline-network; then
        print_info "Removing pipeline-network..."
        docker network rm pipeline-network 2>/dev/null || print_warning "Could not remove network (may still have references)"
    fi
fi

# ============================================
# Clean Local Data (Optional)
# ============================================

if [ "$FULL_CLEANUP" == true ]; then
    print_header "Cleaning Local Data"

    print_warning "Removing data directories..."

    # Create backup timestamp
    BACKUP_TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    BACKUP_DIR="$PROJECT_DIR/data-backups/backup-$BACKUP_TIMESTAMP"

    print_info "Creating backup at: $BACKUP_DIR"
    mkdir -p "$BACKUP_DIR"

    # Backup and remove data directories
    for dir in clickhouse_data postgres_data redis_data superset_data; do
        if [ -d "$PROJECT_DIR/$dir" ]; then
            print_info "Backing up $dir..."
            mv "$PROJECT_DIR/$dir" "$BACKUP_DIR/" || true
        fi
    done

    # Remove logs
    if [ -d "$PROJECT_DIR/airflow/logs" ]; then
        print_info "Removing Airflow logs..."
        rm -rf "$PROJECT_DIR/airflow/logs/*" || true
    fi

    # Remove dbt artifacts
    if [ -d "$PROJECT_DIR/dbt/sales_analytics/target" ]; then
        print_info "Removing dbt target directory..."
        rm -rf "$PROJECT_DIR/dbt/sales_analytics/target" || true
    fi

    print_success "Data backed up to: $BACKUP_DIR"
    print_success "Local data directories cleaned"
fi

# ============================================
# Clean Docker Images (Optional)
# ============================================

if [ "$FULL_CLEANUP" == true ]; then
    print_header "Cleaning Docker Resources"

    read -p "Remove unused Docker images? (y/N) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_info "Removing dangling images..."
        docker image prune -f --filter "dangling=true" 2>/dev/null || true
        print_success "Docker images cleaned"
    fi

    read -p "Remove unused Docker networks? (y/N) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_info "Removing unused networks..."
        docker network prune -f 2>/dev/null || true
        print_success "Docker networks cleaned"
    fi
fi

# ============================================
# Cleanup Airflow (Hard Reset)
# ============================================

if [ "$FULL_CLEANUP" == true ]; then
    print_header "Airflow Hard Reset"

    read -p "Remove Airflow metadata database? (y/N) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        print_warning "Removing Airflow state..."
        rm -f "$PROJECT_DIR/airflow/airflow.db" 2>/dev/null || true
        rm -rf "$PROJECT_DIR/airflow/config" 2>/dev/null || true
        mkdir -p "$PROJECT_DIR/airflow/config"
        print_success "Airflow state removed"
    fi
fi

# ============================================
# Summary
# ============================================

print_header "Teardown Summary"

if [ "$FULL_CLEANUP" == true ]; then
    cat << EOF
${GREEN}Full cleanup completed!${NC}

${YELLOW}Removed:${NC}
  ✓ All containers
  ✓ All volumes
  ✓ Data directories (backed up)
  ✓ Docker networks

${GREEN}To restart:${NC}
  ./scripts/setup.sh

${YELLOW}Data backup location:${NC}
  $BACKUP_DIR

EOF
else
    cat << EOF
${GREEN}Teardown completed!${NC}

${YELLOW}Stopped:${NC}
  ✓ All containers
  ✓ All services

${GREEN}Preserved:${NC}
  ✓ All data directories
  ✓ Environment variables
  ✓ Configuration files

${GREEN}To restart services:${NC}
  docker-compose up -d

${GREEN}To perform full cleanup:${NC}
  ./scripts/teardown.sh --full

EOF
fi

print_success "Teardown script completed!"
