{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('raw', 'product_events') }}
),

cleaned as (
    select
        event_id,
        customer_id,
        lower(trim(event_type)) as event_type,
        event_ts,
        cast(event_ts as date) as event_date,
        event_properties
    from source
)

select * from cleaned
