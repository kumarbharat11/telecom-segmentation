{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('raw', 'consent_purpose_code') }}
),

cleaned as (
    select
        upper(trim(purpose_code)) as purpose_code,
        trim(name) as purpose_name,
        trim(legal_ground) as legal_ground
    from source
)

select * from cleaned
