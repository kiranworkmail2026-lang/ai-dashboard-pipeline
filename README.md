# AI Dashboard Pipeline ---

A comprehensive data analytics pipeline for business/sales domain combining modern data stack tools.

## Technology Stack

- **ClickHouse**: Columnar OLAP database for analytics
- **Apache Airflow**: Workflow orchestration and scheduling
- **dbt**: Data transformation and modeling
- **Apache Superset**: Open-source business intelligence and visualization
- **PostgreSQL**: Metadata storage (Airflow, Superset)
- **Redis**: Caching and message broker for Airflow Celery
- **Airbyte**: (Standalone) Data ingestion and ELT tool

## Target Platform

- Mac Mini with Apple Silicon (ARM64)
- All Docker images configured for arm64 architecture

## Project Structure

```
ai-dashboard-pipeline/
├── docker-compose.yml              # Main orchestration file with all services
├── .env                            # Environment variables (create during setup)
├── .gitignore                      # Git ignore rules
│
├── clickhouse/
│   └── config/
│       └── init.sql               # ClickHouse schema and sample data
│
├── dbt/sales_analytics/
│   ├── dbt_project.yml            # dbt project configuration
│   ├── profiles.yml               # dbt ClickHouse profile
│   └── models/
│       ├── staging/               # Raw data cleaning layer
│       │   ├── stg_orders.sql
│       │   ├── stg_customers.sql
│       │   ├── stg_products.sql
│       │   └── schema.yml
│       └── marts/                 # Business logic and aggregations
│           ├── fct_sales.sql      # Fact table
│           ├── dim_customers.sql  # Customer dimension
│           ├── dim_products.sql   # Product dimension
│           └── schema.yml
│
├── airflow/
│   └── dags/
│       └── sales_pipeline_dag.py  # Daily ETL DAG
│
├── superset/
│   └── superset_config.py         # Superset configuration
│
├── scripts/
│   ├── setup.sh                   # Complete setup and initialization
│   └── teardown.sh                # Cleanup and teardown script
│
└── README.md                       # This file
```

## Quick Start

### Prerequisites

- Docker Desktop (with Docker Compose)
- Mac Mini with Apple Silicon (or any ARM64 system)
- 8GB+ RAM recommended
- 50GB+ disk space recommended

### Setup

1. Clone or download this project
2. Navigate to the project directory
3. Run the setup script:

```bash
./scripts/setup.sh
```

This will:
- Check prerequisites (Docker, Docker Compose)
- Generate secure credentials
- Start all Docker containers
- Wait for services to be healthy
- Initialize Airflow and Superset
- Display service URLs and credentials

### Access Services

After setup completes, access the following services:

| Service | URL | Default Credentials |
|---------|-----|-------------------|
| Airflow | http://localhost:8080 | admin / (generated) |
| Superset | http://localhost:8088 | admin / (generated) |
| ClickHouse | http://localhost:8123/play | clickhouse / (generated) |
| PostgreSQL | localhost:5432 | postgres / (generated) |
| Redis | localhost:6379 | None |

All credentials are stored in `.env` file.

## Data Domain: Business/Sales

### Raw Tables

- **raw_orders**: Sales transactions with order amount and status
- **raw_customers**: Customer master data with demographics
- **raw_products**: Product catalog with pricing and costs
- **raw_payments**: Payment transactions and statuses

### Staging Models (dbt)

- **stg_orders**: Cleaned orders with standardized statuses
- **stg_customers**: Deduplicated customers with full names
- **stg_products**: Validated products with calculated margins

### Mart Models (dbt)

- **fct_sales**: Fact table with complete transaction details
- **dim_customers**: Customer dimension with aggregated metrics (LTV, order count)
- **dim_products**: Product dimension with sales and profitability metrics

## Workflows

### Daily ETL Pipeline

Runs daily at 2 AM UTC via Apache Airflow:

1. **Check ClickHouse Connection**: Validates database availability
2. **Run dbt Models**: Executes staging and mart transformations
3. **Run dbt Tests**: Validates data quality and integrity
4. **Refresh Superset Cache**: Updates dashboard caches (optional)

View the DAG at: http://localhost:8080/dags/sales_pipeline_daily

## dbt Usage

### Local Development

To use dbt locally:

1. Copy the profiles configuration:
   ```bash
   cp dbt/sales_analytics/profiles.yml ~/.dbt/profiles.yml
   ```

2. Update password in `~/.dbt/profiles.yml` with your ClickHouse password

3. Install dbt (if not already installed):
   ```bash
   pip install dbt-clickhouse
   ```

4. Run dbt commands:
   ```bash
   cd dbt/sales_analytics
   dbt run          # Execute all models
   dbt test         # Run data tests
   dbt docs generate  # Generate docs
   dbt docs serve   # View docs at localhost:8000
   ```

### Docker Execution

dbt runs automatically via Airflow DAG. The DAG executes inside the container.

## Airbyte Integration

Airbyte is mentioned as part of the stack but requires standalone deployment:

### Setup Airbyte Locally

1. Install Airbyte:
   ```bash
   curl https://raw.githubusercontent.com/airbytehq/airbyte/master/run-ab-platform.sh | bash
   ```

2. Access Airbyte UI at http://localhost:8000

3. Configure data sources and connections to ClickHouse

4. Create connectors for your data sources

For more information: https://docs.airbyte.com/

## Configuration

### Environment Variables

Key variables in `.env`:

- `CLICKHOUSE_PASSWORD`: ClickHouse admin password
- `POSTGRES_PASSWORD`: PostgreSQL password
- `AIRFLOW_FERNET_KEY`: Airflow encryption key
- `AIRFLOW_SECRET_KEY`: Airflow secret key
- `SUPERSET_SECRET_KEY`: Superset secret key
- `AIRFLOW_ADMIN_PASSWORD`: Airflow admin user password
- `SUPERSET_PASSWORD`: Superset admin user password

⚠️ **IMPORTANT**: Change all `CHANGE_ME` values in production.

### ClickHouse Configuration

Modify `/clickhouse/config/init.sql` to:
- Change table schemas
- Add more sample data
- Create additional tables

Changes take effect when running `./scripts/setup.sh --full` or when ClickHouse container is first created.

### Airflow Configuration

Modify `/airflow/dags/sales_pipeline_dag.py` to:
- Change schedule (currently daily at 2 AM UTC)
- Add or remove tasks
- Configure retries and error handling
- Add notifications

### Superset Configuration

Modify `/superset/superset_config.py` to:
- Add more database connections
- Configure authentication
- Set cache timeouts
- Enable/disable features

## Monitoring and Logs

### View Container Logs

```bash
# All services
docker-compose logs -f

# Specific service
docker-compose logs -f airflow-scheduler

# Follow logs
docker-compose logs -f --tail=100 airflow-webserver
```

### Check Service Health

```bash
# Status of all services
docker-compose ps

# ClickHouse health
curl http://localhost:8123/ping

# Airflow health
curl http://localhost:8080/health

# Superset health
curl http://localhost:8088/health
```

## Stopping Services

### Graceful Stop

```bash
docker-compose down
```

This stops and removes containers but preserves all data.

### Full Cleanup

```bash
./scripts/teardown.sh --full
```

This removes containers, volumes, and optionally backs up data.

## Troubleshooting

### Services not starting

1. Check Docker Desktop is running
2. Check disk space: `docker system df`
3. Review logs: `docker-compose logs [service-name]`
4. Ensure ports are not in use:
   ```bash
   lsof -i :8080  # Airflow
   lsof -i :8088  # Superset
   lsof -i :8123  # ClickHouse
   ```

### dbt connection errors

1. Verify ClickHouse is running: `curl http://localhost:8123/ping`
2. Check credentials in profiles.yml
3. Verify database exists: `docker-compose exec clickhouse clickhouse-client -q "SHOW DATABASES"`

### Airflow DAG not running

1. Check scheduler is running: `docker-compose ps airflow-scheduler`
2. Verify DAG is enabled in UI
3. Check for syntax errors: `docker-compose exec airflow-webserver airflow dags list`
4. Review logs: `docker-compose logs airflow-scheduler`

### PostgreSQL connection issues

1. Wait for PostgreSQL to be fully initialized (up to 30 seconds)
2. Verify migration completed: `docker-compose exec postgres pg_isready`
3. Check credentials match .env file

## Performance Tuning

### For Larger Datasets

1. Increase dbt threads in dbt_project.yml
2. Increase Airflow worker concurrency in docker-compose.yml
3. Increase ClickHouse memory limits in clickhouse config
4. Scale workers: `docker-compose up -d --scale airflow-worker=3`

### Cache Management

1. Redis is used for Airflow and Superset caching
2. Clear cache: `docker-compose exec redis redis-cli FLUSHALL`
3. Monitor Redis: `docker-compose exec redis redis-cli INFO`

## Data Refresh Strategy

- **Raw data**: Sync daily via Airbyte or your preferred tool
- **Staging models**: Run via Airflow DAG (daily)
- **Mart models**: Depend on staging (daily)
- **Superset caches**: Refresh after each DAG run (optional)

## Sample Queries

### ClickHouse - Top Customers by Revenue

```sql
SELECT
    customer_id,
    customer_name,
    SUM(total_revenue) as total_spent,
    COUNT(*) as order_count
FROM sales_analytics.fct_sales
WHERE order_status = 'completed'
GROUP BY customer_id, customer_name
ORDER BY total_spent DESC
LIMIT 10;
```

### ClickHouse - Product Performance

```sql
SELECT
    product_name,
    category,
    SUM(units_sold) as total_units,
    SUM(total_revenue) as total_revenue,
    SUM(total_profit) as total_profit,
    ROUND(100 * SUM(total_profit) / SUM(total_revenue), 2) as profit_margin
FROM sales_analytics.dim_products
GROUP BY product_name, category
ORDER BY total_profit DESC;
```

## Scaling Considerations

### Horizontal Scaling

1. **Airflow Workers**: Scale with `docker-compose up -d --scale airflow-worker=N`
2. **ClickHouse Replication**: See ClickHouse docs for distributed setup
3. **Superset Workers**: Already configured with celery-worker service

### Vertical Scaling

1. Increase Docker resource limits
2. Increase PostgreSQL connection pool
3. Increase Redis memory

## Security Notes

⚠️ This setup is for development/testing. For production:

1. Generate new strong passwords
2. Use SSL/TLS for all connections
3. Configure authentication properly
4. Set up secrets management (HashiCorp Vault, etc.)
5. Implement network policies
6. Regular backups
7. Access control and RBAC
8. Audit logging

## Support and Documentation

- **ClickHouse**: https://clickhouse.com/docs
- **Apache Airflow**: https://airflow.apache.org/docs
- **dbt**: https://docs.getdbt.com
- **Apache Superset**: https://superset.apache.org/docs
- **Redis**: https://redis.io/documentation
- **Airbyte**: https://docs.airbyte.com

## License

This project structure is provided as-is for educational and development purposes.

## Contributing

To extend this pipeline:

1. Add new dbt models in `dbt/sales_analytics/models/`
2. Create new DAGs in `airflow/dags/`
3. Extend ClickHouse schema in `clickhouse/config/init.sql`
4. Configure new Superset connections and dashboards

---

**Last Updated**: March 2026
**Target Environment**: Mac Mini (Apple Silicon)
