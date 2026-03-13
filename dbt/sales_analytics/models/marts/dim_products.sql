-- Product dimension table
-- Aggregated product sales metrics and attributes

{{ config(
    materialized='table',
    tags=['marts', 'dimensions', 'product']
) }}

with products as (
    select * from {{ ref('stg_products') }}
),

orders as (
    select * from {{ ref('stg_orders') }}
),

product_metrics as (
    select
        p.product_id,
        p.product_name,
        p.category,
        p.subcategory,
        p.sku,
        p.unit_price,
        p.cost,
        p.profit_per_unit,
        p.profit_margin_percent,
        p.stock_quantity,
        -- Aggregated sales metrics
        count(distinct o.order_id) as total_orders,
        sum(o.quantity) as units_sold,
        sum(o.order_amount) as total_revenue,
        round(sum(o.order_amount) / nullif(count(distinct o.order_id), 0), 2) as avg_revenue_per_order,
        count(distinct o.customer_id) as unique_customers,
        max(o.order_date) as last_sale_date,
        min(o.order_date) as first_sale_date,
        count(distinct case when o.order_status = 'completed' then o.order_id end) as completed_sales,
        -- Calculate profitability metrics
        round(sum(o.order_amount) - (sum(o.quantity) * p.cost), 2) as total_profit,
        count(distinct case when o.order_status = 'pending' then o.order_id end) as pending_sales,
        now() as load_timestamp
    from products p
    left join orders o on p.product_id = o.product_id
    group by
        p.product_id,
        p.product_name,
        p.category,
        p.subcategory,
        p.sku,
        p.unit_price,
        p.cost,
        p.profit_per_unit,
        p.profit_margin_percent,
        p.stock_quantity
)

select * from product_metrics
