{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('raw', 'consent_registry') }}
),

cleaned as (
    select
        -- consent table has plain numeric IDs, other tables use CUST_XXXXXX
        'CUST_' || lpad(cast(customer_id as varchar), 6, '0') as customer_id,
        upper(trim(purpose_code)) as purpose_code,
        consent_ts
    from source
)

select * from cleaned
