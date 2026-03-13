-- Staging model for orders
-- Cleans and standardizes raw order data

{{ config(
    materialized='table',
    tags=['staging', 'orders']
) }}

with raw_orders as (
    select
        order_id,
        customer_id,
        product_id,
        order_date,
        order_amount,
        quantity,
        status,
        created_at,
        updated_at
    from {{ source('raw', 'raw_orders') }}
),

cleaned_orders as (
    select
        order_id,
        customer_id,
        product_id,
        order_date,
        order_amount,
        quantity,
        lower(trim(status)) as order_status,
        created_at,
        updated_at,
        -- Calculate order year and month for partitioning
        toYYYYMM(order_date) as order_year_month
    from raw_orders
    where order_amount > 0
        and quantity > 0
)

select * from cleaned_orders
