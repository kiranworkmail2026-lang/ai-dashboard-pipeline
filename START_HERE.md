# START HERE - AI Dashboard Pipeline

Welcome! You have a complete, production-ready data analytics pipeline. Here's where to begin.

## 🚀 Quick Start (5 Minutes)

```bash
# 1. Navigate to the project
cd /sessions/vibrant-amazing-knuth/mnt/Claude/ai-dashboard-pipeline

# 2. Run the setup script
./scripts/setup.sh

# 3. Wait for completion (3-5 minutes)
# 4. Access services at URLs provided
```

That's it! The script will:
- ✓ Check prerequisites
- ✓ Generate secure passwords
- ✓ Start all services
- ✓ Initialize databases
- ✓ Create admin users
- ✓ Print URLs and credentials

## 📚 Documentation Guide

Read these in order based on your needs:

### New to the project?
1. **QUICKSTART.md** - 5-minute setup guide
2. **README.md** - Full documentation
3. **FILES_MANIFEST.md** - What's included

### Want to understand the architecture?
1. **README.md** - Overview and structure
2. Project files in order:
   - `docker-compose.yml` - Infrastructure
   - `dbt/` - Data models
   - `airflow/dags/` - Scheduling
   - `superset/` - Analytics

### Need command references?
- **DOCKER_COMMANDS.md** - Docker & Docker Compose commands
- **AIRBYTE_SETUP.md** - Data ingestion setup

### Troubleshooting?
- See "Troubleshooting" in README.md
- Check DOCKER_COMMANDS.md for diagnostics
- View logs: `docker-compose logs -f [service]`

## 🏗️ Project Components

| Component | Purpose | Port | Access |
|-----------|---------|------|--------|
| **ClickHouse** | Data warehouse | 8123 | http://localhost:8123/play |
| **Airflow** | Workflow scheduler | 8080 | http://localhost:8080 |
| **Superset** | Analytics dashboards | 8088 | http://localhost:8088 |
| **PostgreSQL** | Metadata DB | 5432 | localhost:5432 |
| **Redis** | Message broker | 6379 | localhost:6379 |

## 📂 Key Files Overview

```
INFRASTRUCTURE:
  docker-compose.yml  ← All services defined here
  .env               ← Configuration & credentials

DATA WAREHOUSE:
  clickhouse/config/init.sql  ← Schema & sample data

DATA TRANSFORMATION:
  dbt/sales_analytics/
    ├── models/staging/     ← Clean raw data
    ├── models/marts/       ← Business logic
    └── dbt_project.yml     ← Configuration

ORCHESTRATION:
  airflow/dags/sales_pipeline_dag.py  ← Daily ETL

ANALYTICS:
  superset/superset_config.py  ← Configuration

AUTOMATION:
  scripts/setup.sh      ← Setup everything
  scripts/teardown.sh   ← Clean shutdown
```

## 🎯 What You Can Do

### Immediately After Setup

1. **Query sample data:**
   - Go to http://localhost:8123/play
   - Select `sales_analytics` database
   - Run: `SELECT * FROM raw_orders LIMIT 5`

2. **Check transformation status:**
   - Go to http://localhost:8080 (Airflow)
   - Find `sales_pipeline_daily` DAG
   - Trigger it manually or wait for daily run

3. **Create visualizations:**
   - Go to http://localhost:8088 (Superset)
   - Create new dashboard
   - Add ClickHouse queries as charts

### Next Steps

1. **Add your own data:**
   - See AIRBYTE_SETUP.md
   - Connect data sources
   - Load to ClickHouse raw tables

2. **Extend models:**
   - Add new files to `dbt/models/`
   - Run `dbt run` to test
   - Airflow will pick up changes

3. **Create dashboards:**
   - Build in Superset
   - Use mart tables for analytics
   - Schedule refreshes

## 💾 Important Files

### Must Read
- **README.md** - Full documentation
- **QUICKSTART.md** - 5-minute guide
- **docker-compose.yml** - Infrastructure

### Configuration
- **.env** - Credentials & settings
- **dbt_project.yml** - dbt config
- **superset_config.py** - Superset config

### Data
- **clickhouse/config/init.sql** - Schema & sample data

## 🔐 Security Notes

### For Development
The setup script generates random passwords. They're safe.

### For Production
⚠️ Before deploying:
1. Change all CHANGE_ME values in .env
2. Configure SSL/TLS
3. Use strong passwords (min 16 chars)
4. Implement network policies
5. Set up backups
6. Enable audit logging

## 📝 Sample Data

You get 50 sample records:
- 10 customers
- 10 products
- 15 orders
- 15 payments

Perfect for learning and testing.

## 🐳 Docker Commands

```bash
# Check all services running
docker-compose ps

# View logs
docker-compose logs -f clickhouse

# Stop everything
docker-compose down

# Full cleanup (WARNING: deletes data)
./scripts/teardown.sh --full
```

See DOCKER_COMMANDS.md for complete reference.

## 🧪 Verify Everything Works

```bash
# 1. All services running?
docker-compose ps

# 2. ClickHouse responding?
curl http://localhost:8123/ping

# 3. Airflow accessible?
curl http://localhost:8080/health

# 4. Can query data?
docker-compose exec clickhouse clickhouse-client -q "SELECT 1"
```

## 📊 Sample Analytics Queries

### Top Customers by Revenue
```sql
SELECT
    c.full_name,
    SUM(s.total_revenue) as revenue,
    COUNT(*) as orders
FROM sales_analytics.fct_sales s
LEFT JOIN sales_analytics.dim_customers c ON s.customer_id = c.customer_id
WHERE s.order_status = 'completed'
GROUP BY c.customer_id, c.full_name
ORDER BY revenue DESC
LIMIT 10;
```

### Product Performance
```sql
SELECT
    product_name,
    units_sold,
    total_revenue,
    total_profit,
    profit_margin_percent
FROM sales_analytics.dim_products
WHERE units_sold > 0
ORDER BY total_profit DESC;
```

## 🔄 Daily Workflow

The pipeline automatically:
1. **2 AM UTC daily**: Airflow scheduler triggers DAG
2. **Checks ClickHouse**: Verifies connection
3. **Runs dbt**: Transforms raw → staging → marts
4. **Validates data**: Runs dbt tests
5. **Refreshes cache**: Updates Superset (optional)
6. **Logs everything**: Check Airflow for details

You can also trigger manually in Airflow UI.

## 📞 Getting Help

1. **Setup issues?**
   - Check prerequisites: Docker, Docker Compose
   - Review QUICKSTART.md
   - Check docker-compose logs

2. **Data questions?**
   - See sample queries above
   - Check dbt models in `dbt/models/`
   - Query ClickHouse directly

3. **Stuck?**
   - Search error in README.md troubleshooting
   - Check DOCKER_COMMANDS.md
   - Review service logs

## 📚 Documentation Map

```
START_HERE.md (you are here)
├── QUICKSTART.md (5-min setup)
├── README.md (complete docs)
├── AIRBYTE_SETUP.md (data ingestion)
├── DOCKER_COMMANDS.md (command reference)
├── FILES_MANIFEST.md (file listing)
└── This project itself (examples)
```

## ✨ What's Included

✅ **Complete infrastructure** - Docker Compose with all services
✅ **Sample data** - 50 realistic business records
✅ **Data transformations** - dbt models for analytics
✅ **Daily scheduling** - Airflow DAG with error handling
✅ **BI dashboards** - Superset configured and ready
✅ **Data ingestion** - Airbyte integration guide
✅ **Automation scripts** - One-command setup & cleanup
✅ **Comprehensive docs** - 5+ guides with examples

## 🎓 Learn More

- **ClickHouse**: https://clickhouse.com/docs
- **Apache Airflow**: https://airflow.apache.org/docs
- **dbt**: https://docs.getdbt.com
- **Apache Superset**: https://superset.apache.org/docs
- **Airbyte**: https://docs.airbyte.com

## 🚦 Status Check

After running `./scripts/setup.sh`, verify:

- [ ] All containers running: `docker-compose ps`
- [ ] Can access Airflow: http://localhost:8080
- [ ] Can access Superset: http://localhost:8088
- [ ] Can query ClickHouse: http://localhost:8123/play
- [ ] Can login with provided credentials
- [ ] Sample data exists in raw tables

All checked? You're good to go! 🎉

## 🎯 Next Action

```bash
./scripts/setup.sh
```

Then bookmark:
- http://localhost:8080 (Airflow)
- http://localhost:8088 (Superset)
- http://localhost:8123/play (ClickHouse)

---

**Version**: 1.0.0
**Created**: March 2026
**Stack**: ClickHouse + Airbyte + dbt + Airflow + Superset
**Platform**: Mac Mini (Apple Silicon) compatible
