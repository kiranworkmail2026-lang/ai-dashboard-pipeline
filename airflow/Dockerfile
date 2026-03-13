FROM apache/airflow:2.7.3-python3.11

USER airflow
RUN pip install --no-cache-dir \
    dbt-core==1.7.0 \
    dbt-clickhouse==1.7.2 \
    clickhouse-driver==0.2.6 \
    apache-airflow-providers-http==4.10.0

USER airflow
