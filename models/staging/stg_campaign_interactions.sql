{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('raw', 'campaign_interactions') }}
),

cleaned as (
    select
        interaction_id,
        customer_id,
        campaign_id,
        lower(trim(channel)) as channel,
        lower(trim(interaction_type)) as interaction_type,
        interaction_ts,
        cast(interaction_ts as date) as interaction_date
    from source
)

select * from cleaned
