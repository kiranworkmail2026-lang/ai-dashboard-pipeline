# Project Files Manifest

Complete list of all files created for the AI Dashboard Pipeline project.

## File Count: 26 files

## Project Root Files

### Configuration Files
- **docker-compose.yml** (428 lines)
  - Master orchestration file for all services
  - Defines ClickHouse, PostgreSQL, Redis, Airflow, Superset containers
  - Configured for ARM64 (Apple Silicon compatible)
  - Includes health checks and networking

- **.env** (53 lines)
  - Environment variables template
  - Contains placeholder values for all services
  - Credentials for ClickHouse, PostgreSQL, Airflow, Superset
  - Mark all CHANGE_ME values before production use

- **.gitignore** (119 lines)
  - Comprehensive git ignore rules
  - Excludes data, logs, environment files, IDE configs
  - Prevents accidentally committing secrets

### Documentation Files
- **README.md**
  - Comprehensive project documentation
  - Stack overview and target platform info
  - Project structure explanation
  - Setup, configuration, and usage instructions
  - Troubleshooting guide and sample queries

- **QUICKSTART.md**
  - 5-minute quick start guide
  - Prerequisites and step-by-step setup
  - Common tasks and troubleshooting
  - Sample queries for verification

- **AIRBYTE_SETUP.md**
  - Standalone Airbyte integration guide
  - Installation options and instructions
  - ClickHouse connection configuration
  - Source connector examples
  - Monitoring and troubleshooting

- **FILES_MANIFEST.md**
  - This file - manifest of all created files

## ClickHouse Configuration

### `/clickhouse/config/`
- **init.sql** (296 lines)
  - Database and table schema initialization
  - Creates sales_analytics database
  - Defines 4 raw tables: raw_orders, raw_customers, raw_products, raw_payments
  - MergeTree engine with partitioning
  - Sample seed data: 10 customers, 10 products, 15 orders, 15 payments
  - Realistic business/sales domain data

## dbt Configuration

### `/dbt/sales_analytics/`
- **dbt_project.yml** (38 lines)
  - dbt project configuration
  - Profile name: sales_analytics
  - Model materialization (tables)
  - ClickHouse adapter dispatch configuration

- **profiles.yml** (28 lines)
  - dbt connection profiles for ClickHouse
  - Dev and prod environments
  - Network configuration for Docker Compose
  - Placeholder credentials

- **requirements.txt** (19 lines)
  - Python dependencies
  - dbt-core and dbt-clickhouse
  - ClickHouse driver and dependencies
  - Testing frameworks

### `/dbt/sales_analytics/macros/`
- **positive_values.sql** (16 lines)
  - Custom dbt test macro
  - Validates numeric columns for positive values
  - Used in schema tests

### `/dbt/sales_analytics/models/staging/`
- **stg_orders.sql** (38 lines)
  - Staging model for raw orders
  - Cleans and standardizes order data
  - Filters invalid records
  - Adds year_month calculation

- **stg_customers.sql** (41 lines)
  - Staging model for raw customers
  - Standardizes customer information
  - Deduplicates records
  - Creates full_name field

- **stg_products.sql** (44 lines)
  - Staging model for products
  - Validates pricing and cost
  - Calculates profit margins
  - Standardizes categories

- **schema.yml** (174 lines)
  - Source definitions for raw tables
  - Column descriptions and tests
  - Unique and not null constraints
  - Accepted values validation
  - dbt model definitions

### `/dbt/sales_analytics/models/marts/`
- **fct_sales.sql** (78 lines)
  - Fact table for sales transactions
  - Joins orders, customers, products
  - Calculates revenue, cost, profit metrics
  - Date dimension fields
  - Unique sale_id for each transaction

- **dim_customers.sql** (59 lines)
  - Customer dimension table
  - Aggregates: total orders, lifetime value, average order value
  - Dates: signup, first order, last order
  - Status counts: completed vs pending orders
  - Unique product count

- **dim_products.sql** (65 lines)
  - Product dimension table
  - Sales metrics: units sold, revenue, profit
  - Customer metrics: unique buyers
  - Performance dates: first/last sale
  - Order status breakdown

- **schema.yml** (175 lines)
  - Mart table definitions
  - Column descriptions and types
  - Data quality tests
  - Primary key and uniqueness constraints

## Apache Airflow Configuration

### `/airflow/dags/`
- **sales_pipeline_dag.py** (159 lines)
  - Daily ETL pipeline DAG
  - Scheduled: 2 AM UTC daily
  - Task 1: Check ClickHouse connection
  - Task 2: Run dbt models (staging and marts)
  - Task 3: Run dbt tests
  - Task 4: Refresh Superset cache (optional)
  - Error handling and retries
  - CeleryExecutor configuration

## Apache Superset Configuration

### `/superset/`
- **superset_config.py** (74 lines)
  - Superset platform configuration
  - ClickHouse database connection
  - Redis caching configuration
  - PostgreSQL metadata storage
  - Session and security settings
  - Dashboard refresh intervals
  - Admin user configuration

## Scripts

### `/scripts/`
- **setup.sh** (412 lines)
  - Comprehensive setup automation script
  - Prerequisite validation (Docker, Docker Compose)
  - Environment file generation
  - Secure credential generation
  - Service health checks
  - Airflow initialization
  - Superset initialization
  - Detailed colored output
  - Service URL and credential summary
  - **Executable: Yes** (chmod +x)

- **teardown.sh** (274 lines)
  - Clean shutdown and cleanup script
  - Two modes: Normal (preserve data) and Full (delete data)
  - Confirmation prompts for destructive operations
  - Data backup with timestamps
  - Docker resource cleanup
  - Optional: Remove images, networks
  - **Executable: Yes** (chmod +x)

## Additional Files (System)
- **.gitkeep files** (3 files)
  - `/dbt/sales_analytics/models/staging/.gitkeep`
  - `/dbt/sales_analytics/models/marts/.gitkeep`
  - `/airflow/dags/.gitkeep`
  - Ensures empty directories are tracked by git

## Directory Structure

```
ai-dashboard-pipeline/
├── README.md                              (Main documentation)
├── QUICKSTART.md                          (Quick start guide)
├── AIRBYTE_SETUP.md                       (Airbyte integration)
├── FILES_MANIFEST.md                      (This file)
├── docker-compose.yml                     (Service orchestration)
├── .env                                   (Environment configuration)
├── .gitignore                             (Git ignore rules)
│
├── clickhouse/config/
│   └── init.sql                          (ClickHouse initialization)
│
├── dbt/sales_analytics/
│   ├── dbt_project.yml                   (dbt configuration)
│   ├── profiles.yml                      (dbt ClickHouse profile)
│   ├── requirements.txt                  (Python dependencies)
│   ├── macros/
│   │   └── positive_values.sql           (Custom test macro)
│   └── models/
│       ├── staging/
│       │   ├── stg_orders.sql            (Orders staging model)
│       │   ├── stg_customers.sql         (Customers staging model)
│       │   ├── stg_products.sql          (Products staging model)
│       │   ├── schema.yml                (Staging schema definitions)
│       │   └── .gitkeep
│       └── marts/
│           ├── fct_sales.sql             (Sales fact table)
│           ├── dim_customers.sql         (Customer dimension)
│           ├── dim_products.sql          (Product dimension)
│           ├── schema.yml                (Mart schema definitions)
│           └── .gitkeep
│
├── airflow/dags/
│   ├── sales_pipeline_dag.py             (Daily ETL DAG)
│   └── .gitkeep
│
├── superset/
│   └── superset_config.py                (Superset configuration)
│
└── scripts/
    ├── setup.sh                          (Setup automation)
    └── teardown.sh                       (Cleanup automation)
```

## File Size Summary

| Category | Files | Est. Lines | Purpose |
|----------|-------|-----------|---------|
| Infrastructure | 4 | 600 | Docker, .env, .gitignore |
| Documentation | 4 | 1,200 | Guides and manifest |
| ClickHouse | 1 | 296 | Data warehouse schema |
| dbt | 10 | 700 | Data transformation |
| Airflow | 1 | 159 | Workflow orchestration |
| Superset | 1 | 74 | Analytics platform |
| Scripts | 2 | 686 | Automation |
| **Total** | **26** | **~3,700** | Complete pipeline |

## Features Included

### Data Layer
- ✅ ClickHouse OLAP database with sample data
- ✅ 4 raw tables with realistic business domain
- ✅ 15+ sample records per table
- ✅ MergeTree engine with partitioning

### Transformation Layer
- ✅ dbt project for data modeling
- ✅ 3 staging models (cleaning)
- ✅ 3 mart models (business logic)
- ✅ Schema validation and tests
- ✅ Custom test macros

### Orchestration Layer
- ✅ Apache Airflow with daily DAG
- ✅ CeleryExecutor with Redis
- ✅ PostgreSQL metadata database
- ✅ Error handling and retries
- ✅ Health checks

### Analytics Layer
- ✅ Apache Superset with ClickHouse
- ✅ Redis caching
- ✅ Admin user setup
- ✅ Configuration templates

### DevOps
- ✅ Docker Compose orchestration
- ✅ ARM64/Apple Silicon support
- ✅ Automated setup script
- ✅ Cleanup/teardown script
- ✅ Health monitoring

## Target Environment
- **Platform**: Mac Mini (Apple Silicon)
- **Container Architecture**: ARM64
- **Docker Compose**: v1.29+
- **Docker**: Latest stable
- **Minimum Resources**: 8GB RAM, 50GB disk

## Key Credentials
All stored in `.env` file - change before production:
- ClickHouse: clickhouse user
- PostgreSQL: postgres user
- Airflow: admin user
- Superset: admin user
- All use CHANGE_ME placeholders initially

## Quick Reference

### Start Pipeline
```bash
./scripts/setup.sh
```

### Access Services
- Airflow: http://localhost:8080
- Superset: http://localhost:8088
- ClickHouse: http://localhost:8123/play

### Stop Pipeline
```bash
docker-compose down
```

### Full Cleanup
```bash
./scripts/teardown.sh --full
```

---

**Created**: March 12, 2026
**Project**: AI Dashboard Pipeline
**Version**: 1.0.0
**Target**: Business/Sales Analytics with Modern Data Stack
