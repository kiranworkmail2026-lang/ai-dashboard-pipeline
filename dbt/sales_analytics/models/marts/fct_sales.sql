-- Fact table for sales transactions
-- Core business metrics: revenue, quantity, costs, margins
-- Dimensions: customer, product, date

{{ config(
    materialized='table',
    tags=['marts', 'facts', 'sales']
) }}

with orders as (
    select * from {{ ref('stg_orders') }}
),

customers as (
    select * from {{ ref('stg_customers') }}
),

products as (
    select * from {{ ref('stg_products') }}
),

joined as (
    select
        -- Generate unique sale ID
        generateUUIDv4() as sale_id,
        -- IDs and dates
        o.order_id,
        c.customer_id,
        p.product_id,
        o.order_date,
        -- Customer dimensions
        c.full_name as customer_name,
        c.email as customer_email,
        c.country as customer_country,
        c.state as customer_state,
        -- Product dimensions
        p.product_name,
        p.category as product_category,
        p.subcategory as product_subcategory,
        p.sku as product_sku,
        -- Metrics
        o.quantity,
        o.order_amount as total_revenue,
        p.cost * o.quantity as total_cost,
        (o.order_amount - (p.cost * o.quantity)) as profit,
        round((o.order_amount - (p.cost * o.quantity)) / o.order_amount * 100, 2) as profit_margin_pct,
        p.unit_price as product_unit_price,
        p.profit_per_unit * o.quantity as total_profit_per_unit,
        -- Status
        o.order_status,
        -- Date dimensions
        toDate(o.order_date) as order_date_key,
        toYYYYMM(o.order_date) as year_month,
        toYear(o.order_date) as year,
        toMonth(o.order_date) as month,
        toDayOfWeek(o.order_date) as day_of_week,
        -- Metadata
        now() as load_timestamp
    from orders o
    left join customers c on o.customer_id = c.customer_id
    left join products p on o.product_id = p.product_id
)

select * from joined
