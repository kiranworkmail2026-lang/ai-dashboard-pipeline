# Quick Start Guide

Get the AI Dashboard Pipeline running in 5 minutes!

## Prerequisites

- Docker Desktop installed (https://www.docker.com/products/docker-desktop)
- Mac Mini with Apple Silicon (or any ARM64 system)
- 8GB+ RAM
- 20GB+ free disk space

## Step 1: Download and Navigate

```bash
cd /path/to/ai-dashboard-pipeline
```

## Step 2: Run Setup Script

```bash
./scripts/setup.sh
```

This will:
- ✓ Check Docker installation
- ✓ Generate secure passwords
- ✓ Start all containers
- ✓ Initialize databases
- ✓ Create admin users
- ✓ Print all URLs and credentials

**Expected time: 3-5 minutes**

## Step 3: Access Services

After setup completes, you'll see a summary table with URLs:

### Apache Airflow (Data Orchestration)
- **URL**: http://localhost:8080
- **Default User**: admin
- **Password**: (shown in setup output)
- **What to do**:
  - Login
  - Enable the `sales_pipeline_daily` DAG
  - View execution history

### Apache Superset (BI & Dashboards)
- **URL**: http://localhost:8088
- **Default User**: admin
- **Password**: (shown in setup output)
- **What to do**:
  - Login
  - Connect to ClickHouse database
  - Create dashboards

### ClickHouse (Data Warehouse)
- **URL**: http://localhost:8123/play (Web UI)
- **User**: clickhouse
- **Password**: (shown in setup output)
- **What to do**:
  - Run queries on sample data
  - View schema: `SHOW DATABASES`

## Sample Data

The pipeline comes with sample data:

### Customers (10 records)
```sql
SELECT * FROM sales_analytics.raw_customers LIMIT 5;
```

### Products (10 records)
```sql
SELECT * FROM sales_analytics.raw_products LIMIT 5;
```

### Orders (15 records)
```sql
SELECT * FROM sales_analytics.raw_orders LIMIT 5;
```

### Payments (15 records)
```sql
SELECT * FROM sales_analytics.raw_payments LIMIT 5;
```

## Verify Everything Works

### 1. Check All Containers

```bash
docker-compose ps
```

All services should show status "Up".

### 2. Query ClickHouse

```bash
curl "http://localhost:8123/?query=SELECT%201"
```

Should return: `1`

### 3. Check Airflow Health

```bash
curl http://localhost:8080/health
```

### 4. Test dbt (Optional)

From the project directory:

```bash
# Inside the Airflow container
docker-compose exec airflow-webserver bash -c "cd /dbt/sales_analytics && dbt run --profiles-dir /root/.dbt"
```

## First Analytics Query

Once set up, try this query in Superset:

1. Go to http://localhost:8088
2. Click "+" → "SQL query"
3. Select "ClickHouse Sales Analytics" database
4. Paste this query:

```sql
SELECT
    dim_p.product_name,
    SUM(fct.quantity) as total_units,
    SUM(fct.total_revenue) as total_revenue,
    COUNT(DISTINCT fct.customer_id) as unique_customers
FROM sales_analytics.fct_sales fct
LEFT JOIN sales_analytics.dim_products dim_p ON fct.product_id = dim_p.product_id
WHERE fct.order_status = 'completed'
GROUP BY dim_p.product_name
ORDER BY total_revenue DESC
LIMIT 10;
```

5. Click "Run" to see results

## Common Tasks

### View Logs

```bash
# Airflow scheduler
docker-compose logs -f airflow-scheduler

# ClickHouse
docker-compose logs -f clickhouse

# Superset
docker-compose logs -f superset
```

### Restart a Service

```bash
docker-compose restart airflow-webserver
```

### Stop Everything

```bash
docker-compose down
```

Data is preserved. Run `docker-compose up -d` to restart.

### Full Cleanup (WARNING: Deletes Data)

```bash
./scripts/teardown.sh --full
```

## Troubleshooting

### Containers won't start

```bash
# Check Docker is running
docker ps

# Check available memory
docker system df

# Try restarting Docker
# (In Docker Desktop, click whale icon → Restart)
```

### Can't connect to services

```bash
# Wait longer for services to initialize
sleep 30

# Check if ports are in use
lsof -i :8080  # Airflow
lsof -i :8088  # Superset
lsof -i :8123  # ClickHouse
```

### Passwords not working

Check `.env` file:
```bash
cat .env | grep PASSWORD
```

Passwords are generated during setup.

### Airflow DAG won't run

1. Go to http://localhost:8080
2. Find `sales_pipeline_daily` DAG
3. Click the toggle to enable it
4. Click "Trigger DAG" to test

## Next Steps

1. **Explore Sample Data**: Query the raw tables
2. **Create Dashboards**: Build visualizations in Superset
3. **Add Data**: Use Airbyte to ingest your own data sources
4. **Modify Transformations**: Edit dbt models in `dbt/sales_analytics/models/`
5. **Schedule Workflows**: Adjust Airflow DAG schedule

## Documentation

- **Full README**: See `README.md`
- **Airbyte Setup**: See `AIRBYTE_SETUP.md`
- **Docker Compose**: See `docker-compose.yml`
- **dbt Configuration**: See `dbt/sales_analytics/dbt_project.yml`

## Common Commands

```bash
# View all services and status
docker-compose ps

# View real-time logs
docker-compose logs -f [service-name]

# Execute command in container
docker-compose exec [service-name] [command]

# Scale Airflow workers
docker-compose up -d --scale airflow-worker=3

# Clean up unused Docker resources
docker system prune

# Check network connectivity
docker network inspect pipeline-network
```

## Getting Help

1. Check Docker logs: `docker-compose logs [service]`
2. Read full README: `README.md`
3. Visit service UIs for error messages
4. Check system resources: `docker stats`

## Sample Queries for Your Data

### Revenue by Product Category

```sql
SELECT
    product_category,
    SUM(total_revenue) as revenue,
    COUNT(*) as sales_count
FROM sales_analytics.fct_sales
WHERE order_status = 'completed'
GROUP BY product_category
ORDER BY revenue DESC;
```

### Top 10 Customers by Lifetime Value

```sql
SELECT
    full_name,
    email,
    lifetime_value,
    total_orders,
    last_order_date
FROM sales_analytics.dim_customers
WHERE total_orders > 0
ORDER BY lifetime_value DESC
LIMIT 10;
```

### Sales Trend by Month

```sql
SELECT
    year,
    month,
    COUNT(*) as order_count,
    SUM(total_revenue) as monthly_revenue,
    AVG(total_revenue) as avg_order_value
FROM sales_analytics.fct_sales
WHERE order_status = 'completed'
GROUP BY year, month
ORDER BY year DESC, month DESC;
```

---

**That's it!** You now have a complete data analytics pipeline running. 🎉

For more information, see `README.md` and individual service documentation.
