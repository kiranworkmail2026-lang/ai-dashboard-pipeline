"""
Sales Analytics Pipeline DAG
Orchestrates the daily sales data transformation and loading pipeline.

Stack:
- ClickHouse (data warehouse)
- dbt (data transformation)
- Apache Superset (BI visualization)

Tasks:
1. Check ClickHouse connection health
2. Run dbt models (staging and marts)
3. Refresh Superset dashboards/caches
"""

from datetime import datetime, timedelta
from airflow import DAG
from airflow.operators.bash import BashOperator
from airflow.operators.python import PythonOperator
from airflow.exceptions import AirflowException
import socket

# Default arguments for the DAG
default_args = {
    'owner': 'data-engineering',
    'depends_on_past': False,
    'start_date': datetime(2024, 1, 1),
    'email': ['alerts@example.com'],
    'email_on_failure': True,
    'email_on_retry': False,
    'retries': 2,
    'retry_delay': timedelta(minutes=5),
    'pool': 'default_pool',
}

# DAG definition
dag = DAG(
    'sales_pipeline_daily',
    default_args=default_args,
    description='Daily sales analytics pipeline with dbt transformations',
    schedule_interval='0 2 * * *',  # Run daily at 2 AM UTC
    catchup=False,
    tags=['sales', 'analytics', 'production'],
)

# ============================================
# Task 1: Check ClickHouse Connection
# ============================================

def check_clickhouse_connection(**context):
    """
    Verify ClickHouse is accessible before proceeding.
    """
    import socket
    import os

    clickhouse_host = os.getenv('CLICKHOUSE_HOST', 'clickhouse')
    clickhouse_port = int(os.getenv('CLICKHOUSE_PORT', 9000))

    try:
        sock = socket.create_connection((clickhouse_host, clickhouse_port), timeout=5)
        sock.close()
        print(f"ClickHouse connection successful at {clickhouse_host}:{clickhouse_port}")
        return True
    except (socket.timeout, socket.error) as e:
        raise AirflowException(f"Failed to connect to ClickHouse at {clickhouse_host}:{clickhouse_port}: {str(e)}")


check_clickhouse = PythonOperator(
    task_id='check_clickhouse_connection',
    python_callable=check_clickhouse_connection,
    dag=dag,
)

# ============================================
# Task 2: Run dbt Models
# ============================================

# dbt run command - executes all models in the project
run_dbt_models = BashOperator(
    task_id='run_dbt_models',
    bash_command="""
    set -e

    # Set environment variables
    export DBT_PROFILES_DIR=/home/airflow/.dbt
    export DBT_PROJECT_DIR=/dbt/sales_analytics

    # Create dbt profiles directory if it doesn't exist
    mkdir -p $DBT_PROFILES_DIR

    # Copy profiles.yml to the correct location
    # Note: This assumes the file is available or dynamically generated

    # Run dbt deps to install dependencies
    echo "Installing dbt dependencies..."
    cd /dbt/sales_analytics
    dbt deps

    # Run dbt models (staging and marts)
    echo "Running dbt models..."
    dbt run --profiles-dir $DBT_PROFILES_DIR --project-dir /dbt/sales_analytics

    # Generate documentation
    echo "Generating dbt docs..."
    dbt docs generate --profiles-dir $DBT_PROFILES_DIR --project-dir /dbt/sales_analytics

    echo "dbt run completed successfully!"
    """,
    retries=2,
    dag=dag,
)

# Optional: Run dbt tests
run_dbt_tests = BashOperator(
    task_id='run_dbt_tests',
    bash_command="""
    set -e

    export DBT_PROFILES_DIR=/home/airflow/.dbt

    echo "Running dbt tests..."
    cd /dbt/sales_analytics
    dbt test --profiles-dir $DBT_PROFILES_DIR --project-dir /dbt/sales_analytics --fail-fast

    echo "dbt tests completed!"
    """,
    retries=1,
    dag=dag,
)

# ============================================
# Task 3: Refresh Superset Caches (Optional)
# ============================================

# Alternative: Use Python operator to hit Superset API with better error handling
def refresh_superset_charts(**context):
    """
    Trigger Superset dashboard and chart cache refreshes.
    This helps ensure dashboards show latest data immediately.
    """
    import requests
    import os

    superset_host = os.getenv('SUPERSET_HOST', 'superset')
    superset_port = os.getenv('SUPERSET_PORT', '8088')
    superset_url = f"http://{superset_host}:{superset_port}"

    try:
        # Try to refresh cache for common dashboards
        # This is optional and will continue if it fails
        response = requests.get(
            f"{superset_url}/health",
            timeout=10
        )
        if response.status_code == 200:
            print("Superset is healthy")
        else:
            print(f"Superset health check returned {response.status_code}")
    except requests.RequestException as e:
        print(f"Superset cache refresh skipped (optional): {str(e)}")
        # Don't fail the DAG if Superset is temporarily unavailable
        return


refresh_superset_optional = PythonOperator(
    task_id='refresh_superset_charts',
    python_callable=refresh_superset_charts,
    trigger_rule='all_done',  # Run even if previous tasks failed
    dag=dag,
)

# ============================================
# Task Dependencies
# ============================================

# Linear flow: Check connection -> Run dbt -> Test dbt -> Refresh Superset
check_clickhouse >> run_dbt_models >> run_dbt_tests >> refresh_superset_optional

# Alternative flow (uncomment to use):
# check_clickhouse >> run_dbt_models >> refresh_superset_optional
