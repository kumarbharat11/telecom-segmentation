{{
    config(
        materialized='table'
    )
}}

-- wide format: one row per customer, boolean flags for each segment

{% set reference_date = var('reference_date', '2025-07-03') %}

with engagement_metrics as (
    select * from {{ ref('int_customer_engagement_metrics') }}
),

marketing_consent as (
    select * from {{ ref('int_marketing_consent') }}
),

eligible_customers as (
    select
        em.*,
        mc.has_marketing_consent
    from engagement_metrics em
    inner join marketing_consent mc on em.customer_id = mc.customer_id
),

final as (
    select
        customer_id,
        subscription_plan,
        subscription_status,
        status_change_date,
        signup_date,
        
        -- metrics
        total_logins_30d,
        days_since_last_activity,
        total_support_tickets_90d,
        open_rate_60d,
        active_days_last_14d,
        active_days_prior_14d,
        
        -- segments
        case
            when subscription_status = 'active'
                and subscription_plan = 'premium'
                and active_days_last_14d >= 5
                and open_rate_60d > 0.30
            then true else false
        end as is_high_value_engaged,
        
        case
            when subscription_status = 'active'
                and active_days_last_14d = 0
                and active_days_30_60d_ago > 0
            then true else false
        end as is_at_risk_dormant,
        
        case
            when subscription_status = 'active'
                and subscription_plan in ('basic', 'standard')
                and total_logins_30d >= 10
                and total_support_tickets_90d = 0
            then true else false
        end as is_upgrade_candidate,
        
        case
            when subscription_status = 'churned'
                and status_change_date >= cast('{{ reference_date }}' as date) - interval '90 days'
                and pre_churn_open_rate > 0.20
            then true else false
        end as is_winback_target,
        
        case
            when subscription_status = 'active'
                and active_days_prior_14d > 0
                and active_days_last_14d < (active_days_prior_14d * 0.5)
            then true else false
        end as is_engagement_declining,
        
        -- how many segments they're in
        (case when subscription_status = 'active' and subscription_plan = 'premium' and active_days_last_14d >= 5 and open_rate_60d > 0.30 then 1 else 0 end)
        + (case when subscription_status = 'active' and active_days_last_14d = 0 and active_days_30_60d_ago > 0 then 1 else 0 end)
        + (case when subscription_status = 'active' and subscription_plan in ('basic', 'standard') and total_logins_30d >= 10 and total_support_tickets_90d = 0 then 1 else 0 end)
        + (case when subscription_status = 'churned' and status_change_date >= cast('{{ reference_date }}' as date) - interval '90 days' and pre_churn_open_rate > 0.20 then 1 else 0 end)
        + (case when subscription_status = 'active' and active_days_prior_14d > 0 and active_days_last_14d < (active_days_prior_14d * 0.5) then 1 else 0 end)
        as total_segments_assigned,
        
        -- meta
        cast('{{ reference_date }}' as date) as segment_computed_date,
        current_timestamp as model_run_at

    from eligible_customers
)

select * from final
