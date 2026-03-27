# Superset Configuration
# Connects to ClickHouse and configures visualization platform

import os
from datetime import timedelta

# Flask settings
FLASK_ENV = 'production'
SECRET_KEY = os.getenv('SUPERSET_SECRET_KEY', 'CHANGE_ME_SECRET_KEY')

# Database configuration
# Superset uses SQLAlchemy for metadata storage
SQLALCHEMY_DATABASE_URI = os.getenv(
    'SQLALCHEMY_DATABASE_URI',
    'postgresql://postgres:CHANGE_ME@localhost:5432/superset'
)
SQLALCHEMY_TRACK_MODIFICATIONS = False

# ClickHouse database connection for data exploration
# This will be available in Superset's database list
DATABASES = {
    'ClickHouse Sales Analytics': {
        'driver': 'ClickHouse',
        'host': os.getenv('CLICKHOUSE_HOST', 'localhost'),
        'port': int(os.getenv('CLICKHOUSE_PORT', 9000)),
        'database': os.getenv('CLICKHOUSE_DB', 'sales_analytics'),
        'username': os.getenv('CLICKHOUSE_USER', 'clickhouse'),
        'password': os.getenv('CLICKHOUSE_PASSWORD', 'CHANGE_ME'),
    }
}

# Redis configuration for caching
# Supports REDIS_URL (Railway/cloud) or REDIS_HOST+REDIS_PORT (local docker-compose)
REDIS_URL = os.getenv('REDIS_URL', None)
if not REDIS_URL:
    REDIS_HOST = os.getenv('REDIS_HOST', 'localhost')
    REDIS_PORT = int(os.getenv('REDIS_PORT', 6379))
    REDIS_DB = 0
    REDIS_URL = f'redis://{REDIS_HOST}:{REDIS_PORT}/{REDIS_DB}'

# Celery configuration for async tasks
CELERY_BROKER_URL = REDIS_URL
CELERY_RESULT_BACKEND = REDIS_URL

# Cache configuration
CACHE_DEFAULT_TIMEOUT = 60 * 15  # 15 minutes
CACHE_CONFIG = {
    'CACHE_TYPE': 'redis',
    'CACHE_REDIS_URL': REDIS_URL,
}

# Security
WTF_CSRF_ENABLED = True
PREVENT_UNSAFE_DB_CONNECTIONS = True

# Session timeout (in minutes)
PERMANENT_SESSION_LIFETIME = timedelta(hours=24)

# Data source cache settings
DATA_CACHE_MAX_SIZE = 1024 * 1024 * 100  # 100MB
THUMBNAIL_CACHE_CONFIG = {
    'CACHE_TYPE': 'redis',
    'CACHE_REDIS_URL': REDIS_URL,
}

# Logging configuration
LOG_LEVEL = 'INFO'

# Features
ENABLE_PROXY_FIX = True
RESULTS_BACKEND = REDIS_URL
RESULTS_BACKEND_USE_MSGPACK = True

# Default settings
DEFAULT_DB_ENGINE_DISPLAY_NAME = 'ClickHouse Sales Analytics'

# Allow sampling for large datasets
SAMPLES_PERCENT_MAX = 100

# SQL Lab configuration
SQLLAB_DEFAULT_DBID = 1  # First database connection
SQL_MAX_ROW = 10000

# Time series
CHART_DEFAULT_SPACING = 10

# Superset admin user (created during initialization)
ADMIN_USERNAME = os.getenv('SUPERSET_USERNAME', 'admin')
ADMIN_EMAIL = os.getenv('SUPERSET_EMAIL', 'admin@superset.local')
ADMIN_PASSWORD = os.getenv('SUPERSET_PASSWORD', 'CHANGE_ME')

# Allow table joins
ALLOW_USER_EXCEL_DOWNLOAD = True

# Performance
SUPER_UPDATE_INTERVAL = 30000  # ms
SQLGLOT_SCAN_FOR_COLUMN_LINEAGE = False

# Timed refresh intervals for dashboards (in minutes)
DASHBOARD_AUTO_REFRESH_MIN = 5
DASHBOARD_AUTO_REFRESH_INTERVALS = [
    {'label': '5 minutes', 'value': 5},
    {'label': '15 minutes', 'value': 15},
    {'label': '30 minutes', 'value': 30},
    {'label': '1 hour', 'value': 60},
]
