{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('raw', 'customers') }}
),

cleaned as (
    select
        customer_id,
        lower(trim(email)) as email,
        -- strip trailing slashes, take first number if there are multiple
        regexp_replace(
            split_part(phone_number, '/', 1),
            '[^0-9+]',
            ''
        ) as phone_number,
        signup_date,
        lower(trim(subscription_plan)) as subscription_plan,
        lower(trim(subscription_status)) as subscription_status,
        status_change_date
    from source
)

select * from cleaned
