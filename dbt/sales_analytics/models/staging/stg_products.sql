-- Staging model for products
-- Cleans product data and standardizes categories

{{ config(
    materialized='table',
    tags=['staging', 'products']
) }}

with raw_products as (
    select
        product_id,
        product_name,
        category,
        subcategory,
        unit_price,
        cost,
        sku,
        stock_quantity,
        created_at,
        updated_at
    from {{ source('raw', 'raw_products') }}
),

cleaned_products as (
    select
        product_id,
        trim(product_name) as product_name,
        lower(trim(category)) as category,
        lower(trim(subcategory)) as subcategory,
        unit_price,
        cost,
        upper(trim(sku)) as sku,
        stock_quantity,
        created_at,
        updated_at,
        -- Calculate profit margin
        (unit_price - cost) as profit_per_unit,
        round((unit_price - cost) / unit_price * 100, 2) as profit_margin_percent
    from raw_products
    where unit_price > 0
        and cost >= 0
        and sku is not null
)

select * from cleaned_products
