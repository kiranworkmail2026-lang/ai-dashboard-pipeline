-- Customer dimension table
-- Aggregated customer metrics and attributes

{{ config(
    materialized='table',
    tags=['marts', 'dimensions', 'customer']
) }}

with customers as (
    select * from {{ ref('stg_customers') }}
),

orders as (
    select * from {{ ref('stg_orders') }}
),

customer_metrics as (
    select
        c.customer_id,
        c.full_name,
        c.email,
        c.phone,
        c.country,
        c.state,
        c.city,
        c.postal_code,
        c.signup_date,
        -- Aggregated metrics from orders
        count(distinct o.order_id) as total_orders,
        sum(o.order_amount) as lifetime_value,
        round(avg(o.order_amount), 2) as avg_order_value,
        max(o.order_date) as last_order_date,
        min(o.order_date) as first_order_date,
        count(distinct case when o.order_status = 'completed' then o.order_id end) as completed_orders,
        count(distinct case when o.order_status = 'pending' then o.order_id end) as pending_orders,
        count(distinct o.product_id) as unique_products_purchased,
        now() as load_timestamp
    from customers c
    left join orders o on c.customer_id = o.customer_id
    group by
        c.customer_id,
        c.full_name,
        c.email,
        c.phone,
        c.country,
        c.state,
        c.city,
        c.postal_code,
        c.signup_date
)

select * from customer_metrics
