# Docker Commands Reference

Quick reference for common Docker and Docker Compose commands for managing the AI Dashboard Pipeline.

## Service Management

### Start All Services

```bash
# Start in background
docker-compose up -d

# Start with logs visible
docker-compose up

# Rebuild images and start
docker-compose up -d --build
```

### Stop All Services

```bash
# Stop (preserve containers and data)
docker-compose down

# Stop specific service
docker-compose stop airflow-webserver

# Stop all Airflow-related services
docker-compose stop airflow-webserver airflow-scheduler airflow-worker
```

### Restart Services

```bash
# Restart all services
docker-compose restart

# Restart specific service
docker-compose restart superset

# Force restart (stop then start)
docker-compose down superset
docker-compose up -d superset
```

### View Service Status

```bash
# List all services and status
docker-compose ps

# Show running processes in a service
docker-compose top airflow-webserver

# Check service stats
docker stats pipeline-airflow-webserver
```

## Logs and Debugging

### View Logs

```bash
# View logs for all services
docker-compose logs

# Follow logs in real-time
docker-compose logs -f

# View last 100 lines
docker-compose logs --tail=100

# Follow specific service
docker-compose logs -f clickhouse

# View logs since specific time
docker-compose logs --since 2024-03-12
```

### Execute Commands in Containers

```bash
# Interactive bash shell
docker-compose exec clickhouse bash

# Run single command
docker-compose exec clickhouse clickhouse-client -q "SELECT 1"

# Run as specific user
docker-compose exec -u postgres postgres psql --version

# Without pseudo-TTY (for scripts)
docker-compose exec -T airflow-webserver airflow dags list
```

### Inspect Container

```bash
# View detailed container info
docker inspect pipeline-clickhouse

# Get container IP
docker inspect -f '{{.NetworkSettings.IPAddress}}' pipeline-clickhouse

# View environment variables
docker inspect -e CLICKHOUSE_PASSWORD pipeline-clickhouse
```

## Database Operations

### ClickHouse

```bash
# Access ClickHouse client
docker-compose exec clickhouse clickhouse-client

# Run query
docker-compose exec clickhouse clickhouse-client -q "SELECT version()"

# Execute SQL file
docker-compose exec clickhouse clickhouse-client < query.sql

# Create backup (inside container)
docker-compose exec clickhouse clickhouse-client --query "BACKUP DATABASE sales_analytics"

# Verify data exists
docker-compose exec clickhouse clickhouse-client -q "SELECT COUNT(*) FROM sales_analytics.raw_orders"
```

### PostgreSQL

```bash
# Access PostgreSQL client
docker-compose exec postgres psql -U postgres

# Run query
docker-compose exec postgres psql -U postgres -c "SELECT version()"

# Dump database
docker-compose exec postgres pg_dump -U postgres airflow_superset > backup.sql

# Restore database
docker-compose exec -T postgres psql -U postgres airflow_superset < backup.sql

# List databases
docker-compose exec postgres psql -U postgres -l
```

### Redis

```bash
# Access Redis CLI
docker-compose exec redis redis-cli

# Check connection
docker-compose exec redis redis-cli PING

# View memory usage
docker-compose exec redis redis-cli INFO memory

# Clear all data (CAUTION!)
docker-compose exec redis redis-cli FLUSHALL

# Monitor commands in real-time
docker-compose exec redis redis-cli MONITOR
```

## Airflow Operations

### DAG Management

```bash
# List all DAGs
docker-compose exec airflow-webserver airflow dags list

# List running DAGs
docker-compose exec airflow-webserver airflow dags list-runs

# Trigger DAG manually
docker-compose exec airflow-webserver airflow dags trigger -e 2024-03-12 sales_pipeline_daily

# Test DAG syntax
docker-compose exec airflow-webserver airflow dags test sales_pipeline_daily 2024-03-12

# Clear DAG state
docker-compose exec airflow-webserver airflow dags delete sales_pipeline_daily
```

### User Management

```bash
# List users
docker-compose exec airflow-webserver airflow users list

# Create new user
docker-compose exec airflow-webserver airflow users create \
    --username newuser \
    --firstname New \
    --lastname User \
    --role Admin \
    --email new@example.com \
    --password password123

# Change password
docker-compose exec airflow-webserver airflow users update-password newuser newpassword

# Delete user
docker-compose exec airflow-webserver airflow users delete newuser
```

### Task Execution

```bash
# Run specific task
docker-compose exec airflow-webserver airflow tasks run sales_pipeline_daily check_clickhouse_connection 2024-03-12

# Test task
docker-compose exec airflow-webserver airflow tasks test sales_pipeline_daily check_clickhouse_connection 2024-03-12
```

## dbt Operations

### Run dbt in Container

```bash
# Run all models
docker-compose exec airflow-webserver dbt run --profiles-dir /root/.dbt --project-dir /dbt/sales_analytics

# Run specific model
docker-compose exec airflow-webserver dbt run -s stg_orders --profiles-dir /root/.dbt

# Run tests
docker-compose exec airflow-webserver dbt test --profiles-dir /root/.dbt --project-dir /dbt/sales_analytics

# Generate docs
docker-compose exec airflow-webserver dbt docs generate --profiles-dir /root/.dbt

# Dry run (parse without executing)
docker-compose exec airflow-webserver dbt parse --profiles-dir /root/.dbt
```

## Superset Operations

### Admin Tasks

```bash
# Create admin user
docker-compose exec superset superset fab create-admin \
    --username admin \
    --firstname Admin \
    --lastname User \
    --email admin@example.com \
    --password password

# Change admin password
docker-compose exec superset superset fab update-user -u admin --password newpassword

# Migrate database
docker-compose exec superset superset db upgrade

# Initialize
docker-compose exec superset superset init

# Load examples
docker-compose exec superset superset load_examples
```

## Volume Management

### Inspect Volumes

```bash
# List all volumes
docker volume ls

# Inspect specific volume
docker volume inspect pipeline-clickhouse_data

# Find volume path
docker inspect -f '{{range .Mounts}}{{.Source}}{{end}}' pipeline-clickhouse
```

### Backup Data

```bash
# Backup ClickHouse volume
docker run --rm -v pipeline-clickhouse_data:/data -v $(pwd):/backup alpine tar czf /backup/clickhouse-backup.tar.gz /data

# Backup PostgreSQL volume
docker run --rm -v pipeline-postgres_data:/data -v $(pwd):/backup alpine tar czf /backup/postgres-backup.tar.gz /data

# Backup Superset volume
docker run --rm -v pipeline-superset_data:/data -v $(pwd):/backup alpine tar czf /backup/superset-backup.tar.gz /data
```

## Network Operations

### Inspect Network

```bash
# List networks
docker network ls

# Inspect pipeline network
docker network inspect pipeline-network

# Test connectivity between containers
docker-compose exec clickhouse ping postgres

# Check DNS resolution
docker-compose exec airflow-webserver nslookup clickhouse
```

## Health Checks

### Verify Service Health

```bash
# ClickHouse
curl http://localhost:8123/ping

# Airflow
curl http://localhost:8080/health

# Superset
curl http://localhost:8088/health

# PostgreSQL (from container)
docker-compose exec postgres pg_isready

# Redis (from container)
docker-compose exec redis redis-cli PING
```

## System Cleanup

### Clean Up Docker

```bash
# Remove stopped containers
docker container prune

# Remove unused images
docker image prune

# Remove unused volumes
docker volume prune

# Remove unused networks
docker network prune

# Complete cleanup (CAUTION!)
docker system prune -a --volumes
```

### Remove Specific Items

```bash
# Remove specific container
docker rm pipeline-clickhouse

# Remove specific image
docker rmi clickhouse/clickhouse-server:23.11-alpine

# Remove specific volume
docker volume rm pipeline-clickhouse_data

# Remove specific network
docker network rm pipeline-network
```

## Performance Monitoring

### Container Stats

```bash
# Live stats for all containers
docker stats

# Stats for specific container
docker stats pipeline-clickhouse

# Stats with streaming disabled
docker stats --no-stream

# Save stats to file
docker stats > docker-stats.txt
```

### Resource Usage

```bash
# System-wide Docker usage
docker system df

# Detailed volume usage
docker system df -v

# Image sizes
docker images --format "{{.Repository}}:{{.Tag}} {{.Size}}"
```

## Logging

### View Docker Daemon Logs

```bash
# macOS
log stream --predicate 'process == "Docker"' --level debug

# Linux with journalctl
journalctl -u docker -f
```

### Export Logs

```bash
# Export all logs to file
docker-compose logs > all-logs.txt

# Export specific service logs
docker-compose logs superset > superset-logs.txt

# Export with timestamps
docker-compose logs --timestamps > logs-with-time.txt
```

## Useful Aliases

Add these to your `.bashrc` or `.zshrc` for convenience:

```bash
# Aliases for common commands
alias dc='docker-compose'
alias dcp='docker-compose ps'
alias dcl='docker-compose logs -f'
alias dce='docker-compose exec'

# Usage: dcl clickhouse
# Usage: dce clickhouse clickhouse-client -q "SELECT 1"
```

## Emergency Commands

### Force Stop and Remove Everything

```bash
# WARNING: This removes all containers, networks, and volumes
docker-compose down -v
docker system prune -a --volumes --force
```

### Recover from Corrupted State

```bash
# Reset everything
docker-compose down -v
rm -rf clickhouse_data postgres_data redis_data superset_data
docker-compose up -d
./scripts/setup.sh
```

### Check Disk Space

```bash
# See what's using disk space
docker system df -v

# Find large volumes
docker volume ls --format "{{.Name}}" | while read vol; do
    echo "Volume: $vol"
    docker run --rm -v $vol:/data alpine du -sh /data 2>/dev/null || echo "N/A"
done
```

## Scaling Services

### Scale Workers

```bash
# Scale Airflow workers to 3
docker-compose up -d --scale airflow-worker=3

# Update to 5 workers
docker-compose up -d --scale airflow-worker=5

# Remove all workers (scale to 0)
docker-compose up -d --scale airflow-worker=0
```

### Update Service

```bash
# Pull latest image and restart
docker-compose pull superset
docker-compose up -d superset

# Rebuild specific service
docker-compose build --no-cache superset
docker-compose up -d superset
```

---

**Note**: Always test commands in development before using in production.

For more information, see:
- Docker Compose docs: https://docs.docker.com/compose/
- Docker CLI docs: https://docs.docker.com/engine/reference/commandline/
