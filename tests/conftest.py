"""
Shared fixtures and configuration for E2E pipeline tests.
"""
import os
import pytest
import subprocess


# ──────────────────────────────────────────────
# Config helpers
# ──────────────────────────────────────────────

CLICKHOUSE_HOST = os.getenv("CLICKHOUSE_HOST", "localhost")
CLICKHOUSE_PORT = int(os.getenv("CLICKHOUSE_PORT", "9000"))
CLICKHOUSE_HTTP_PORT = int(os.getenv("CLICKHOUSE_HTTP_PORT", "8123"))
CLICKHOUSE_USER = os.getenv("CLICKHOUSE_USER", "clickhouse")
CLICKHOUSE_PASSWORD = os.getenv("CLICKHOUSE_PASSWORD", "cTafTsohfrwfxdh6")
CLICKHOUSE_DB = os.getenv("CLICKHOUSE_DB", "sales_analytics")

AIRFLOW_URL = os.getenv("AIRFLOW_URL", "http://localhost:8080")
AIRFLOW_USER = os.getenv("AIRFLOW_USER", "admin")
AIRFLOW_PASSWORD = os.getenv("AIRFLOW_PASSWORD", "admin123!")

SUPERSET_URL = os.getenv("SUPERSET_URL", "http://localhost:8088")
SUPERSET_USER = os.getenv("SUPERSET_USER", "admin")
SUPERSET_PASSWORD = os.getenv("SUPERSET_PASSWORD", "admin123!")


# ──────────────────────────────────────────────
# Fixtures
# ──────────────────────────────────────────────

@pytest.fixture(scope="session")
def ch_client():
    """ClickHouse HTTP client fixture (no extra driver needed)."""
    import urllib.request
    import urllib.parse
    import json

    class CHClient:
        def __init__(self, host, http_port, user, password, database):
            self.base_url = f"http://{host}:{http_port}"
            self.params = {"user": user, "password": password, "database": database}

        def query(self, sql, fmt="JSONEachRow"):
            params = {**self.params, "query": sql}
            if fmt:
                params["query"] += f" FORMAT {fmt}"
            url = self.base_url + "/?" + urllib.parse.urlencode(params)
            req = urllib.request.Request(url)
            with urllib.request.urlopen(req, timeout=10) as resp:
                raw = resp.read().decode()
            if fmt == "JSONEachRow":
                return [json.loads(line) for line in raw.strip().splitlines() if line]
            return raw.strip()

        def scalar(self, sql):
            """Return a single scalar value."""
            params = {**self.params, "query": sql}
            url = self.base_url + "/?" + urllib.parse.urlencode(params)
            req = urllib.request.Request(url)
            with urllib.request.urlopen(req, timeout=10) as resp:
                return resp.read().decode().strip()

    return CHClient(CLICKHOUSE_HOST, CLICKHOUSE_HTTP_PORT, CLICKHOUSE_USER, CLICKHOUSE_PASSWORD, CLICKHOUSE_DB)


@pytest.fixture(scope="session")
def airflow_session():
    """Requests session pre-authenticated with Airflow basic auth."""
    import requests
    from requests.auth import HTTPBasicAuth

    session = requests.Session()
    session.auth = HTTPBasicAuth(AIRFLOW_USER, AIRFLOW_PASSWORD)
    session.headers.update({"Content-Type": "application/json"})
    return session


@pytest.fixture(scope="session")
def superset_token():
    """JWT token for Superset API calls."""
    import requests

    resp = requests.post(
        f"{SUPERSET_URL}/api/v1/security/login",
        json={"username": SUPERSET_USER, "password": SUPERSET_PASSWORD,
              "provider": "db", "refresh": True},
        timeout=10,
    )
    assert resp.status_code == 200, f"Superset login failed: {resp.text}"
    return resp.json()["access_token"]


@pytest.fixture(scope="session")
def superset_session(superset_token):
    """Requests session pre-authenticated with Superset JWT."""
    import requests

    session = requests.Session()
    session.headers.update({
        "Authorization": f"Bearer {superset_token}",
        "Content-Type": "application/json",
    })
    return session
