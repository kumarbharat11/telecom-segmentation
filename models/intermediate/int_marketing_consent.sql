{{
    config(
        materialized='view'
    )
}}

-- customers who have any marketing consent (PP_011 through PP_017)

with consent_registry as (
    select * from {{ ref('stg_consent_registry') }}
),

consent_purposes as (
    select * from {{ ref('stg_consent_purpose_code') }}
),

marketing_consent_purposes as (
    select purpose_code
    from consent_purposes
    where purpose_code in ('PP_011', 'PP_012', 'PP_013', 'PP_014', 'PP_015', 'PP_016', 'PP_017')
),

-- at least one marketing consent → eligible
customers_with_marketing_consent as (
    select distinct
        cr.customer_id,
        true as has_marketing_consent
    from consent_registry cr
    inner join marketing_consent_purposes mcp 
        on cr.purpose_code = mcp.purpose_code
)

select * from customers_with_marketing_consent
