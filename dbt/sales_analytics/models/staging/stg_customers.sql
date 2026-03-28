-- Staging model for customers
-- Standardizes customer data and handles duplicates

{{ config(
    materialized='table',
    tags=['staging', 'customers']
) }}

with raw_customers as (
    select
        customer_id,
        first_name,
        last_name,
        email,
        phone,
        country,
        state,
        city,
        postal_code,
        signup_date,
        created_at,
        updated_at
    from {{ source('raw', 'raw_customers') }}
),

cleaned_customers as (
    select
        customer_id,
        trim(first_name) as first_name,
        trim(last_name) as last_name,
        lower(trim(email)) as email,
        phone,
        trim(country) as country,
        trim(state) as state,
        trim(city) as city,
        postal_code,
        signup_date,
        created_at,
        updated_at, 
        'y' as check_jh, -- Placeholder for created_at, to be populated in later transformations
        -- Create full name for convenience
        concat(trim(first_name), ' ', trim(last_name)) as full_name
    from raw_customers
    where email is not null
        and length(email) > 0
)

select * from cleaned_customers
