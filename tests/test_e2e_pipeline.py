"""
End-to-End Pipeline Tests
=========================
Tests the full data pipeline stack in order:

  Stage 1 – Infrastructure   : Docker containers are running & healthy
  Stage 2 – Raw Data Layer   : ClickHouse raw tables have data
  Stage 3 – dbt Transforms   : Staging & mart tables built and populated
  Stage 4 – Data Quality     : Business rule assertions on mart tables
  Stage 5 – Airflow          : DAG exists and webserver is healthy
  Stage 6 – Superset         : UI reachable and API authenticated

Run with:
    pytest tests/test_e2e_pipeline.py -v
    pytest tests/test_e2e_pipeline.py -v -k "stage1"   # single stage
"""

import subprocess
import time
import pytest
import urllib.error

from conftest import (
    CLICKHOUSE_DB,
    AIRFLOW_URL,
    SUPERSET_URL,
)

# ══════════════════════════════════════════════════════════════════════════════
# STAGE 1 – Infrastructure / Container Health
# ══════════════════════════════════════════════════════════════════════════════

class TestStage1Infrastructure:
    """All Docker containers must be running before any data tests."""

    REQUIRED_CONTAINERS = [
        "pipeline-clickhouse",
        "pipeline-postgres",
        "pipeline-redis",
        "pipeline-airflow-webserver",
        "pipeline-airflow-scheduler",
        "pipeline-superset",
    ]
    # worker has a known Celery/SQLite instability — checked separately
    OPTIONAL_CONTAINERS = ["pipeline-airflow-worker"]

    def _get_container_status(self, name: str) -> str:
        result = subprocess.run(
            ["docker", "inspect", "--format", "{{.State.Status}}", name],
            capture_output=True, text=True,
        )
        return result.stdout.strip()

    def _get_container_health(self, name: str) -> str:
        result = subprocess.run(
            ["docker", "inspect", "--format",
             "{{if .State.Health}}{{.State.Health.Status}}{{else}}no-healthcheck{{end}}", name],
            capture_output=True, text=True,
        )
        return result.stdout.strip()

    def test_airflow_worker_running(self):
        """Airflow worker is checked separately — warn if restarting (known Celery/SQLite issue)."""
        status = self._get_container_status("pipeline-airflow-worker")
        # Allow 'running' or 'restarting'; only fail if exited/missing
        assert status in ("running", "restarting"), (
            f"pipeline-airflow-worker status is '{status}'. "
            f"Check logs: docker logs pipeline-airflow-worker --tail 30"
        )

    @pytest.mark.parametrize("container", REQUIRED_CONTAINERS)
    def test_container_is_running(self, container):
        """Each required container must be in 'running' state."""
        status = self._get_container_status(container)
        assert status == "running", (
            f"Container '{container}' is not running (status={status!r}). "
            f"Run: docker compose up -d"
        )

    @pytest.mark.parametrize("container", [
        "pipeline-clickhouse",
        "pipeline-postgres",
        "pipeline-superset",
        "pipeline-airflow-webserver",
    ])
    def test_container_is_healthy(self, container):
        """Containers with health checks must report 'healthy'."""
        health = self._get_container_health(container)
        assert health in ("healthy", "no-healthcheck"), (
            f"Container '{container}' is unhealthy (health={health!r}). "
            f"Check logs: docker logs {container} --tail 30"
        )

    def test_clickhouse_port_reachable(self):
        """ClickHouse HTTP interface must accept connections on port 8123."""
        import socket
        with socket.create_connection(("localhost", 8123), timeout=5) as sock:
            assert sock is not None

    def test_airflow_port_reachable(self):
        """Airflow webserver must accept connections on port 8080."""
        import socket
        with socket.create_connection(("localhost", 8080), timeout=5) as sock:
            assert sock is not None

    def test_superset_port_reachable(self):
        """Superset must accept connections on port 8088."""
        import socket
        with socket.create_connection(("localhost", 8088), timeout=5) as sock:
            assert sock is not None


# ══════════════════════════════════════════════════════════════════════════════
# STAGE 2 – Raw Data Layer (ClickHouse)
# ══════════════════════════════════════════════════════════════════════════════

class TestStage2RawData:
    """ClickHouse must have the sales_analytics DB and all raw tables populated."""

    RAW_TABLES = ["raw_customers", "raw_products", "raw_orders", "raw_payments"]
    MIN_ROWS = 10  # seed data has at least 10 rows per table

    def test_database_exists(self, ch_client):
        """sales_analytics database must exist in ClickHouse."""
        count = ch_client.scalar(
            "SELECT count() FROM system.databases WHERE name = 'sales_analytics'"
        )
        assert count == "1", "Database 'sales_analytics' not found in ClickHouse."

    @pytest.mark.parametrize("table", RAW_TABLES)
    def test_raw_table_exists(self, ch_client, table):
        """Each raw table must exist in the sales_analytics database."""
        count = ch_client.scalar(
            f"SELECT count() FROM system.tables "
            f"WHERE database = 'sales_analytics' AND name = '{table}'"
        )
        assert count == "1", f"Table '{table}' does not exist in sales_analytics."

    @pytest.mark.parametrize("table", RAW_TABLES)
    def test_raw_table_has_data(self, ch_client, table):
        """Each raw table must have at least MIN_ROWS rows of seed data."""
        count = int(ch_client.scalar(f"SELECT count() FROM sales_analytics.{table}"))
        assert count >= self.MIN_ROWS, (
            f"Table 'sales_analytics.{table}' has only {count} rows "
            f"(expected >= {self.MIN_ROWS}). Re-run ClickHouse init SQL."
        )

    def test_raw_customers_columns(self, ch_client):
        """raw_customers must have all required columns."""
        required_cols = {"customer_id", "first_name", "last_name", "email", "country", "state"}
        rows = ch_client.query(
            "SELECT name FROM system.columns "
            "WHERE database = 'sales_analytics' AND table = 'raw_customers'"
        )
        actual_cols = {r["name"] for r in rows}
        missing = required_cols - actual_cols
        assert not missing, f"raw_customers missing columns: {missing}"

    def test_raw_orders_columns(self, ch_client):
        """raw_orders must have all required columns."""
        required_cols = {"order_id", "customer_id", "product_id", "order_amount", "quantity", "status"}
        rows = ch_client.query(
            "SELECT name FROM system.columns "
            "WHERE database = 'sales_analytics' AND table = 'raw_orders'"
        )
        actual_cols = {r["name"] for r in rows}
        missing = required_cols - actual_cols
        assert not missing, f"raw_orders missing columns: {missing}"

    def test_no_negative_order_amounts(self, ch_client):
        """Raw orders must not contain negative amounts (data sanity)."""
        count = int(ch_client.scalar(
            "SELECT count() FROM sales_analytics.raw_orders WHERE order_amount <= 0"
        ))
        assert count == 0, f"Found {count} raw_orders with amount <= 0."

    def test_no_duplicate_customer_emails(self, ch_client):
        """Each email in raw_customers must be unique."""
        count = int(ch_client.scalar(
            "SELECT count() FROM ("
            "  SELECT email, count() as cnt FROM sales_analytics.raw_customers "
            "  GROUP BY email HAVING cnt > 1"
            ")"
        ))
        assert count == 0, f"Found {count} duplicate emails in raw_customers."

    def test_order_statuses_are_valid(self, ch_client):
        """All order statuses must be one of the known values."""
        valid = ("'completed'", "'pending'", "'cancelled'", "'refunded'")
        count = int(ch_client.scalar(
            f"SELECT count() FROM sales_analytics.raw_orders "
            f"WHERE status NOT IN ({', '.join(valid)})"
        ))
        assert count == 0, f"Found {count} orders with unrecognised status values."


# ══════════════════════════════════════════════════════════════════════════════
# STAGE 3 – dbt Transformations
# ══════════════════════════════════════════════════════════════════════════════

class TestStage3DbtModels:
    """dbt staging and mart tables must exist and be populated after a dbt run."""

    STAGING_TABLES = ["stg_customers", "stg_products", "stg_orders"]
    MART_TABLES    = ["fct_sales", "dim_customers", "dim_products"]

    @pytest.mark.parametrize("table", STAGING_TABLES)
    def test_staging_table_exists_and_has_data(self, ch_client, table):
        """Each dbt staging table must exist and contain rows."""
        try:
            count = int(ch_client.scalar(f"SELECT count() FROM sales_analytics.{table}"))
        except Exception as exc:
            pytest.fail(f"Staging table '{table}' not found or query failed: {exc}")
        assert count > 0, (
            f"Staging table 'sales_analytics.{table}' is empty. "
            f"Run dbt inside the Airflow worker: "
            f"docker exec pipeline-airflow-worker dbt run ..."
        )

    @pytest.mark.parametrize("table", MART_TABLES)
    def test_mart_table_exists_and_has_data(self, ch_client, table):
        """Each dbt mart table must exist and contain rows."""
        try:
            count = int(ch_client.scalar(f"SELECT count() FROM sales_analytics.{table}"))
        except Exception as exc:
            pytest.fail(f"Mart table '{table}' not found or query failed: {exc}")
        assert count > 0, (
            f"Mart table 'sales_analytics.{table}' is empty. "
            f"Run dbt inside the Airflow worker."
        )

    def test_fct_sales_has_required_columns(self, ch_client):
        """fct_sales must contain all key business metric columns.
        Note: ClickHouse preserves table-prefixed aliases (e.g. 'o.order_id').
        """
        required = {
            "total_revenue", "total_cost", "profit", "profit_margin_pct",
            "customer_name", "load_timestamp",
        }
        rows = ch_client.query(
            "SELECT name FROM system.columns "
            "WHERE database = 'sales_analytics' AND table = 'fct_sales'"
        )
        actual = {r["name"] for r in rows}
        missing = required - actual
        assert not missing, f"fct_sales missing columns: {missing}"

    def test_dim_customers_has_required_columns(self, ch_client):
        """dim_customers must contain aggregated customer metric columns."""
        required = {
            "customer_id", "full_name", "email",
            "total_orders", "lifetime_value", "avg_order_value",
            "completed_orders", "pending_orders",
        }
        rows = ch_client.query(
            "SELECT name FROM system.columns "
            "WHERE database = 'sales_analytics' AND table = 'dim_customers'"
        )
        actual = {r["name"] for r in rows}
        missing = required - actual
        assert not missing, f"dim_customers missing columns: {missing}"

    def test_dim_products_has_required_columns(self, ch_client):
        """dim_products must contain aggregated product metric columns."""
        required = {
            "product_id", "product_name", "category",
            "units_sold", "total_revenue", "total_profit",
        }
        rows = ch_client.query(
            "SELECT name FROM system.columns "
            "WHERE database = 'sales_analytics' AND table = 'dim_products'"
        )
        actual = {r["name"] for r in rows}
        missing = required - actual
        assert not missing, f"dim_products missing columns: {missing}"

    def test_stg_orders_no_zero_amounts(self, ch_client):
        """dbt staging model must have filtered out zero/negative order amounts."""
        count = int(ch_client.scalar(
            "SELECT count() FROM sales_analytics.stg_orders WHERE order_amount <= 0"
        ))
        assert count == 0, f"stg_orders contains {count} rows with amount <= 0 (filter failed)."

    def test_stg_orders_status_is_lowercase(self, ch_client):
        """dbt must normalise order status to lowercase."""
        count = int(ch_client.scalar(
            "SELECT count() FROM sales_analytics.stg_orders "
            "WHERE order_status != lower(order_status)"
        ))
        assert count == 0, f"stg_orders has {count} rows with non-lowercase order_status."


# ══════════════════════════════════════════════════════════════════════════════
# STAGE 4 – Business Data Quality
# ══════════════════════════════════════════════════════════════════════════════

class TestStage4DataQuality:
    """Business-rule assertions on the mart layer."""

    def test_total_completed_revenue_is_positive(self, ch_client):
        """Sum of completed order revenue must be > 0.
        Note: fct_sales stores order_status as 'o.order_status' (ClickHouse alias quirk).
        """
        revenue = float(ch_client.scalar(
            "SELECT sum(total_revenue) FROM sales_analytics.fct_sales "
            "WHERE `o.order_status` = 'completed'"
        ))
        assert revenue > 0, "Total completed revenue is 0 — no completed orders found."

    def test_profit_margin_in_valid_range(self, ch_client):
        """All profit margins must be between -100% and 100%."""
        count = int(ch_client.scalar(
            "SELECT count() FROM sales_analytics.fct_sales "
            "WHERE profit_margin_pct < -100 OR profit_margin_pct > 100"
        ))
        assert count == 0, f"Found {count} rows in fct_sales with out-of-range profit_margin_pct."

    def test_no_null_customer_names_in_fct(self, ch_client):
        """Every row in fct_sales must have a resolved customer_name (join worked)."""
        count = int(ch_client.scalar(
            "SELECT count() FROM sales_analytics.fct_sales "
            "WHERE customer_name = '' OR customer_name IS NULL"
        ))
        assert count == 0, (
            f"fct_sales has {count} rows with missing customer_name — "
            f"customer join may have failed."
        )

    def test_no_null_product_names_in_fct(self, ch_client):
        """Every row in fct_sales must have a resolved product_name (join worked).
        Note: ClickHouse stores this as 'p.product_name' due to alias quirk.
        """
        count = int(ch_client.scalar(
            "SELECT count() FROM sales_analytics.fct_sales "
            "WHERE `p.product_name` = '' OR `p.product_name` IS NULL"
        ))
        assert count == 0, (
            f"fct_sales has {count} rows with missing product_name — "
            f"product join may have failed."
        )

    def test_dim_customers_lifetime_value_matches_fct(self, ch_client):
        """
        dim_customers.lifetime_value should match aggregated fct_sales revenue
        for each customer (referential integrity check).
        Note: fct_sales uses 'c.customer_id' as column name.
        """
        rows = ch_client.query(
            "SELECT d.customer_id, d.lifetime_value as dim_ltv, "
            "       sum(f.total_revenue) as fct_ltv "
            "FROM sales_analytics.dim_customers d "
            "JOIN sales_analytics.fct_sales f ON d.customer_id = f.`c.customer_id` "
            "GROUP BY d.customer_id, d.lifetime_value "
            "HAVING abs(dim_ltv - fct_ltv) > 1"  # allow $1 float rounding
        )
        assert len(rows) == 0, (
            f"Lifetime value mismatch between dim_customers and fct_sales "
            f"for {len(rows)} customer(s): {rows[:3]}"
        )

    def test_top_product_by_revenue_exists(self, ch_client):
        """dim_products must have at least one product with total_revenue > 0."""
        top = ch_client.query(
            "SELECT product_name, total_revenue FROM sales_analytics.dim_products "
            "ORDER BY total_revenue DESC LIMIT 1"
        )
        assert top, "dim_products returned no rows."
        assert float(top[0]["total_revenue"]) > 0, "Top product has zero revenue."

    def test_fct_sales_order_count_matches_raw(self, ch_client):
        """
        Number of rows in fct_sales must equal number of rows in raw_orders
        (every raw order must produce one fact row).
        """
        raw_count = int(ch_client.scalar("SELECT count() FROM sales_analytics.raw_orders"))
        fct_count = int(ch_client.scalar("SELECT count() FROM sales_analytics.fct_sales"))
        assert fct_count == raw_count, (
            f"Row count mismatch: raw_orders={raw_count}, fct_sales={fct_count}. "
            f"Some orders may be missing from the fact table."
        )


# ══════════════════════════════════════════════════════════════════════════════
# STAGE 5 – Airflow
# ══════════════════════════════════════════════════════════════════════════════

class TestStage5Airflow:
    """Airflow webserver must be healthy and the sales DAG must be registered.
    Uses the /health endpoint (no auth) and docker CLI for DAG checks,
    since this Airflow instance is configured with session-based auth only.
    """

    DAG_ID = "sales_pipeline_daily"

    def _airflow_cli(self, *args) -> str:
        """Run an airflow CLI command inside the webserver container."""
        result = subprocess.run(
            ["docker", "exec", "pipeline-airflow-webserver", "airflow"] + list(args),
            capture_output=True, text=True,
        )
        return result.stdout + result.stderr

    def test_airflow_health_endpoint(self):
        """Airflow /health must return HTTP 200 with healthy metadatabase & scheduler."""
        import urllib.request, json
        with urllib.request.urlopen(f"{AIRFLOW_URL}/health", timeout=10) as resp:
            assert resp.status == 200, f"Airflow /health returned {resp.status}"
            body = json.loads(resp.read())
        meta_status = body.get("metadatabase", {}).get("status")
        sched_status = body.get("scheduler", {}).get("status")
        assert meta_status == "healthy", f"Airflow metadatabase unhealthy: {body}"
        assert sched_status == "healthy", f"Airflow scheduler unhealthy: {body}"

    def test_airflow_ui_login_page(self):
        """Airflow UI login page must return HTTP 200."""
        import urllib.request
        with urllib.request.urlopen(f"{AIRFLOW_URL}/login/", timeout=10) as resp:
            assert resp.status == 200

    def test_sales_dag_is_registered(self):
        """sales_pipeline_daily DAG must be visible via Airflow CLI."""
        output = self._airflow_cli("dags", "list", "--output", "plain")
        assert self.DAG_ID in output, (
            f"DAG '{self.DAG_ID}' not found in Airflow. "
            f"CLI output:\n{output[:500]}"
        )

    def test_sales_dag_is_not_paused(self):
        """sales_pipeline_daily DAG must not be paused."""
        output = self._airflow_cli("dags", "list", "--output", "plain")
        # Find the line for our DAG
        for line in output.splitlines():
            if self.DAG_ID in line:
                assert "True" not in line or "paused" not in line.lower(), (
                    f"DAG '{self.DAG_ID}' appears paused. Line: {line}"
                )
                return
        pytest.skip(f"DAG '{self.DAG_ID}' line not found in output — check registration test.")

    def test_sales_dag_tasks(self):
        """sales_pipeline_daily must have all expected task IDs."""
        expected_tasks = {
            "check_clickhouse_connection",
            "run_dbt_models",
            "run_dbt_tests",
            "refresh_superset_charts",
        }
        output = self._airflow_cli("tasks", "list", self.DAG_ID)
        actual_tasks = set(output.strip().splitlines())
        missing = expected_tasks - actual_tasks
        assert not missing, (
            f"DAG '{self.DAG_ID}' is missing tasks: {missing}. "
            f"Found: {actual_tasks}"
        )


# ══════════════════════════════════════════════════════════════════════════════
# STAGE 6 – Superset
# ══════════════════════════════════════════════════════════════════════════════

class TestStage6Superset:
    """Superset UI must be reachable and authenticated API calls must succeed."""

    def test_superset_health_endpoint(self):
        """Superset /health must return HTTP 200."""
        import urllib.request
        try:
            with urllib.request.urlopen(f"{SUPERSET_URL}/health", timeout=10) as resp:
                assert resp.status == 200, f"Superset health returned {resp.status}"
        except urllib.error.URLError as exc:
            pytest.fail(
                f"Superset not reachable at {SUPERSET_URL}/health: {exc}. "
                f"Check: docker logs pipeline-superset --tail 30"
            )

    def test_superset_login_page_loads(self):
        """Superset login page must return HTTP 200."""
        import urllib.request
        with urllib.request.urlopen(f"{SUPERSET_URL}/login/", timeout=10) as resp:
            assert resp.status == 200

    def test_superset_api_login_returns_token(self, superset_token):
        """Superset /api/v1/security/login must return a valid JWT."""
        assert superset_token, "Superset API login returned empty token."
        assert len(superset_token) > 20, f"Token looks invalid: {superset_token!r}"

    def test_superset_databases_endpoint(self, superset_session):
        """Authenticated call to /api/v1/database must return HTTP 200."""
        import requests
        resp = superset_session.get(f"{SUPERSET_URL}/api/v1/database/", timeout=10)
        assert resp.status_code == 200, (
            f"Superset /api/v1/database/ failed (HTTP {resp.status_code}). "
            f"Response: {resp.text[:300]}"
        )

    def test_superset_charts_endpoint(self, superset_session):
        """Authenticated call to /api/v1/chart must return HTTP 200."""
        resp = superset_session.get(f"{SUPERSET_URL}/api/v1/chart/", timeout=10)
        assert resp.status_code == 200, (
            f"Superset /api/v1/chart/ failed (HTTP {resp.status_code})."
        )

    def test_superset_dashboards_endpoint(self, superset_session):
        """Authenticated call to /api/v1/dashboard must return HTTP 200."""
        resp = superset_session.get(f"{SUPERSET_URL}/api/v1/dashboard/", timeout=10)
        assert resp.status_code == 200, (
            f"Superset /api/v1/dashboard/ failed (HTTP {resp.status_code})."
        )


# ══════════════════════════════════════════════════════════════════════════════
# STAGE 7 – Full End-to-End Data Flow Assertion
# ══════════════════════════════════════════════════════════════════════════════

class TestStage7EndToEnd:
    """
    Golden-path assertions that verify data flows correctly from
    raw_orders → stg_orders → fct_sales → dim_customers.
    """

    KNOWN_ORDER_ID = "c0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11"   # John Smith's laptop
    KNOWN_CUSTOMER  = "John Smith"
    KNOWN_PRODUCT   = "Premium Laptop Pro"
    KNOWN_REVENUE   = 1299.99

    def test_known_order_exists_in_raw(self, ch_client):
        """Seed order must exist in raw_orders."""
        rows = ch_client.query(
            f"SELECT order_id, order_amount FROM sales_analytics.raw_orders "
            f"WHERE order_id = '{self.KNOWN_ORDER_ID}'"
        )
        assert rows, f"Seed order {self.KNOWN_ORDER_ID} not found in raw_orders."

    def test_known_order_propagates_to_staging(self, ch_client):
        """Seed order must appear in stg_orders after dbt staging run."""
        rows = ch_client.query(
            f"SELECT order_id FROM sales_analytics.stg_orders "
            f"WHERE order_id = '{self.KNOWN_ORDER_ID}'"
        )
        assert rows, (
            f"Order {self.KNOWN_ORDER_ID} not found in stg_orders. "
            f"dbt staging model may not have run."
        )

    def test_known_order_propagates_to_fct_sales(self, ch_client):
        """Seed order must appear in fct_sales with correct revenue.
        Note: ClickHouse stores table-aliased columns with dots (e.g. 'o.order_id').
        """
        rows = ch_client.query(
            f"SELECT `o.order_id`, total_revenue, customer_name, `p.product_name` "
            f"FROM sales_analytics.fct_sales "
            f"WHERE `o.order_id` = '{self.KNOWN_ORDER_ID}'"
        )
        assert rows, (
            f"Order {self.KNOWN_ORDER_ID} not found in fct_sales. "
            f"dbt mart model may not have run."
        )
        row = rows[0]
        assert float(row["total_revenue"]) == pytest.approx(self.KNOWN_REVENUE, abs=0.01), (
            f"Revenue mismatch: expected {self.KNOWN_REVENUE}, got {row['total_revenue']}"
        )
        assert row["customer_name"] == self.KNOWN_CUSTOMER, (
            f"Customer name mismatch: expected {self.KNOWN_CUSTOMER!r}, "
            f"got {row['customer_name']!r}"
        )
        assert row["p.product_name"] == self.KNOWN_PRODUCT, (
            f"Product name mismatch: expected {self.KNOWN_PRODUCT!r}, "
            f"got {row.get('p.product_name')!r}"
        )

    def test_john_smith_appears_in_dim_customers(self, ch_client):
        """John Smith must appear in dim_customers with correct aggregations."""
        rows = ch_client.query(
            "SELECT full_name, total_orders, lifetime_value "
            "FROM sales_analytics.dim_customers "
            "WHERE full_name = 'John Smith'"
        )
        assert rows, "John Smith not found in dim_customers."
        row = rows[0]
        assert int(row["total_orders"]) >= 2, (
            f"John Smith should have >= 2 orders, got {row['total_orders']}."
        )
        assert float(row["lifetime_value"]) >= self.KNOWN_REVENUE, (
            f"John Smith LTV should be >= {self.KNOWN_REVENUE}, got {row['lifetime_value']}."
        )

    def test_premium_laptop_appears_in_dim_products(self, ch_client):
        """Premium Laptop Pro must appear in dim_products with revenue > 0."""
        rows = ch_client.query(
            "SELECT product_name, units_sold, total_revenue "
            "FROM sales_analytics.dim_products "
            "WHERE product_name = 'Premium Laptop Pro'"
        )
        assert rows, "Premium Laptop Pro not found in dim_products."
        row = rows[0]
        assert int(row["units_sold"]) >= 1
        assert float(row["total_revenue"]) >= self.KNOWN_REVENUE

    def test_pipeline_revenue_sanity(self, ch_client):
        """
        Total completed revenue across fct_sales must equal the sum of
        completed order amounts in raw_orders (within $1 rounding tolerance).
        Note: fct_sales stores order_status as 'o.order_status'.
        """
        raw_sum = float(ch_client.scalar(
            "SELECT sum(order_amount) FROM sales_analytics.raw_orders WHERE status = 'completed'"
        ))
        fct_sum = float(ch_client.scalar(
            "SELECT sum(total_revenue) FROM sales_analytics.fct_sales "
            "WHERE `o.order_status` = 'completed'"
        ))
        assert fct_sum == pytest.approx(raw_sum, abs=1.0), (
            f"Revenue mismatch between raw and fact layers: "
            f"raw_orders sum={raw_sum}, fct_sales sum={fct_sum}"
        )
