# Airbyte Integration Guide

Airbyte is a standalone open-source data integration platform for ELT (Extract, Load, Transform) operations. This guide explains how to integrate it with your pipeline.

## Why Not in docker-compose.yml?

Airbyte is purposely excluded from docker-compose.yml because:

1. **Manages Its Own Containers**: Airbyte uses its own container management system (abctl)
2. **Complex Dependencies**: Requires PostgreSQL, Redis, and multiple microservices
3. **Self-Contained**: Best deployed and managed independently
4. **Flexibility**: Can run on different infrastructure than other pipeline components

## Installation Options

### Option 1: Local Installation (Recommended for Development)

#### Prerequisites

- Docker Desktop
- 4GB+ RAM
- 10GB+ disk space

#### Steps

1. Download Airbyte:
   ```bash
   # macOS with Apple Silicon
   curl -L https://raw.githubusercontent.com/airbytehq/airbyte/master/run-ab-platform.sh | bash
   ```

   Or for other platforms:
   ```bash
   git clone https://github.com/airbytehq/airbyte.git
   cd airbyte
   ```

2. Navigate to the Airbyte directory and start:
   ```bash
   # If using the shell script
   # It will start automatically

   # If cloning the repo
   cd airbyte
   ./run-ab-platform.sh
   ```

3. Access Airbyte:
   - URL: http://localhost:8000
   - Username: airbyte
   - Password: password

### Option 2: Standalone Container

Create a separate docker-compose file for Airbyte:

```yaml
version: '3.8'

services:
  airbyte:
    image: airbyte/airbyte:latest
    platform: linux/arm64
    ports:
      - "8000:8000"
    environment:
      AIRBYTE_WORKSPACE_DOCKER_MOUNT: /tmp/airbyte_local
    volumes:
      - airbyte_data:/airbyte/data
      - /var/run/docker.sock:/var/run/docker.sock
    networks:
      - pipeline-network

volumes:
  airbyte_data:

networks:
  pipeline-network:
    external: true
```

Save as `docker-compose-airbyte.yml` and run:
```bash
docker-compose -f docker-compose-airbyte.yml up -d
```

### Option 3: Cloud Deployment

Use Airbyte Cloud: https://cloud.airbyte.com

No local infrastructure needed. Best for production deployments.

## Connecting Airbyte to ClickHouse

### Step 1: Create a ClickHouse Connection

1. In Airbyte UI, go to "Settings" → "Sources"
2. Create a new source connection to your data origin (e.g., PostgreSQL, API, CSV)
3. Configure source credentials

### Step 2: Create ClickHouse Destination

1. In Airbyte UI, go to "Settings" → "Destinations"
2. Click "New Destination"
3. Select "ClickHouse"
4. Enter connection details:
   - Host: `clickhouse` (if running on same network) or `localhost` (if local)
   - Port: `9000`
   - Username: `clickhouse`
   - Password: (your CLICKHOUSE_PASSWORD from .env)
   - Database: `sales_analytics`
   - Default schema: `raw`

### Step 3: Create Sync Connection

1. Go to "Connections" → "New connection"
2. Select your source and ClickHouse destination
3. Configure:
   - Replication frequency (e.g., Daily, Hourly)
   - Sync mode (Full Refresh, Incremental)
   - Destination namespace: `sales_analytics`
   - Stream configuration

### Step 4: Trigger Initial Sync

1. Click "Sync now"
2. Monitor sync progress in the "Sync" tab
3. Verify data in ClickHouse

## Supported Source Connectors

Airbyte has 400+ connectors including:

### Databases
- PostgreSQL
- MySQL
- MongoDB
- Oracle
- SQLite
- SQL Server

### Cloud Services
- Salesforce
- HubSpot
- Stripe
- Google Sheets
- Slack

### APIs
- REST API
- GraphQL
- Custom API

### Files
- S3
- GCS
- FTP
- Local files

### Analytics
- Google Analytics
- Facebook Ads
- LinkedIn Ads

See full list: https://docs.airbyte.com/integrations

## Data Flow

```
Source System (PostgreSQL, API, etc.)
         ↓
    Airbyte Extract
         ↓
    Load to ClickHouse (raw tables)
         ↓
   dbt Transformation (via Airflow)
         ↓
   ClickHouse Staging Models
         ↓
   ClickHouse Mart Models
         ↓
   Apache Superset Dashboards
```

## Integration with Airflow

### Option 1: Trigger Airbyte from Airflow

Create an Airflow DAG task to trigger Airbyte syncs:

```python
from airflow.operators.http import SimpleHttpOperator

trigger_airbyte_sync = SimpleHttpOperator(
    task_id='trigger_airbyte_sync',
    http_conn_id='airbyte_api',
    endpoint='/api/v1/connections/6203296192d2340149e8e3b3/sync',
    method='POST',
    dag=dag,
)
```

### Option 2: Airbyte Triggers dbt

Configure Airbyte to run dbt after each load:

1. In Airbyte, go to Connection settings
2. Add "Normalization" (if available)
3. Configure dbt as normalization tool

### Option 3: Separate Orchestration

Run Airbyte on its own schedule, with dbt pipeline running independently.

## Configuration Examples

### PostgreSQL Source → ClickHouse

```
Source (PostgreSQL):
- Host: source-db.example.com
- Database: sales_db
- Schema: public
- Tables: orders, customers, products

Destination (ClickHouse):
- Host: clickhouse
- Database: sales_analytics
- Schema: raw_postgresql
```

### REST API Source → ClickHouse

```
Source (REST API):
- URL: https://api.example.com/v1
- Authenticator: Bearer Token
- Pagination: Cursor-based

Destination (ClickHouse):
- Database: sales_analytics
- Schema: raw_api
```

### CSV/S3 Files → ClickHouse

```
Source (S3):
- Bucket: data-ingestion
- Path: sales/*.csv
- File format: CSV
- Encoding: UTF-8

Destination (ClickHouse):
- Database: sales_analytics
- Schema: raw_files
```

## Monitoring and Logs

### View Sync History

1. In Airbyte UI, select your connection
2. Go to "Sync History" tab
3. Click on any sync to see details

### Airbyte Logs Location

Logs are stored in the Airbyte Docker containers:

```bash
# Check logs
docker logs airbyte-server

# Follow logs
docker logs -f airbyte-scheduler
```

## Troubleshooting

### Connection Test Fails

1. Verify firewall rules
2. Check credentials
3. Ensure source/destination are accessible
4. Review Airbyte logs

### Data Not Appearing in ClickHouse

1. Check sync history for errors
2. Verify destination schema/database exists
3. Confirm write permissions on ClickHouse
4. Check ClickHouse table names match Airbyte output

### High Memory Usage

1. Reduce sync batch size
2. Run syncs at staggered times
3. Limit number of concurrent syncs
4. Monitor Docker resource limits

## Best Practices

### 1. Data Quality
- Set up validation in source systems
- Configure error handling (skip vs. fail)
- Regular data audits

### 2. Performance
- Use incremental sync when possible
- Schedule large syncs during off-peak hours
- Monitor ClickHouse performance

### 3. Security
- Use encrypted connections (TLS/SSL)
- Store credentials in secrets manager
- Implement network policies
- Audit data access

### 4. Governance
- Document data lineage
- Implement data contracts
- Create data dictionaries
- Version control configurations

### 5. Scaling
- Use Airbyte Cloud for production
- Implement multiple connectors
- Parallelize independent syncs
- Monitor and optimize query performance

## Advanced Configurations

### Custom Transformations

Use Airbyte's Normalization feature:

```sql
-- Example dbt transformation
{{ config(materialized='table') }}

select
    _airbyte_raw_id,
    json_extract_scalar(_airbyte_data, '$.id') as order_id,
    json_extract_scalar(_airbyte_data, '$.amount') as amount,
    _airbyte_extracted_at
from {{ source('airbyte', 'raw_orders') }}
```

### Incremental Sync Configuration

For large datasets, use cursor-based incremental sync:

1. Identify cursor field (e.g., `updated_at` timestamp)
2. Set sync mode to "Incremental Append"
3. Configure history to keep initial state

### API Rate Limiting Handling

For rate-limited APIs:
1. Set appropriate batch sizes
2. Configure request timeout
3. Implement exponential backoff
4. Schedule syncs with delays

## Resources

- **Airbyte Documentation**: https://docs.airbyte.com
- **Airbyte Connectors**: https://docs.airbyte.com/integrations
- **Airbyte API**: https://airbyte-server.readme.io
- **Community**: https://slack.airbyte.io
- **GitHub**: https://github.com/airbytehq/airbyte

## Next Steps

1. Install Airbyte using one of the options above
2. Configure your source connectors
3. Set up ClickHouse destination
4. Create sync connections
5. Integrate with Airflow DAG if needed
6. Monitor syncs and validate data

---

For detailed Airbyte documentation, visit: https://docs.airbyte.com/
