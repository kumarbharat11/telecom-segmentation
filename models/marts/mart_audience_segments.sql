{{
    config(
        materialized='table'
    )
}}

-- long-format segment assignments: one row per customer per segment
-- only customers with marketing consent are eligible (inner join)

{% set reference_date = var('reference_date', '2025-07-03') %}

with engagement_metrics as (
    select * from {{ ref('int_customer_engagement_metrics') }}
),

marketing_consent as (
    select * from {{ ref('int_marketing_consent') }}
),

-- only keep customers with consent
eligible_customers as (
    select
        em.*,
        mc.has_marketing_consent
    from engagement_metrics em
    inner join marketing_consent mc on em.customer_id = mc.customer_id
),

-- apply segment logic
segmented as (
    select
        customer_id,
        subscription_plan,
        subscription_status,
        
        total_logins_30d,
        days_since_last_activity,
        total_support_tickets_90d,
        open_rate_60d,
        active_days_last_14d,
        active_days_prior_14d,
        
        -- premium + active recently + good open rate
        case
            when subscription_status = 'active'
                and subscription_plan = 'premium'
                and active_days_last_14d >= 5
                and open_rate_60d > 0.30
            then true
            else false
        end as is_high_value_engaged,
        
        -- no activity in 14d but was active 30-60d ago
        case
            when subscription_status = 'active'
                and active_days_last_14d = 0
                and active_days_30_60d_ago > 0
            then true
            else false
        end as is_at_risk_dormant,
        
        -- basic/standard, heavy usage, no support issues
        case
            when subscription_status = 'active'
                and subscription_plan in ('basic', 'standard')
                and total_logins_30d >= 10
                and total_support_tickets_90d = 0
            then true
            else false
        end as is_upgrade_candidate,
        
        -- recently churned but was engaged with emails
        case
            when subscription_status = 'churned'
                and status_change_date >= cast('{{ reference_date }}' as date) - interval '90 days'
                and pre_churn_open_rate > 0.20
            then true
            else false
        end as is_winback_target,
        
        -- activity dropped by more than half vs prior 14d
        case
            when subscription_status = 'active'
                and active_days_prior_14d > 0
                and active_days_last_14d < (active_days_prior_14d * 0.5)
            then true
            else false
        end as is_engagement_declining

    from eligible_customers
),

-- unpivot: one row per customer-segment
final as (
    select
        customer_id,
        subscription_plan,
        subscription_status,
        total_logins_30d,
        days_since_last_activity,
        total_support_tickets_90d,
        open_rate_60d,
        active_days_last_14d,
        active_days_prior_14d,
        'high_value_engaged' as segment_name,
        is_high_value_engaged as is_in_segment
    from segmented
    where is_high_value_engaged = true
    
    union all
    
    select
        customer_id,
        subscription_plan,
        subscription_status,
        total_logins_30d,
        days_since_last_activity,
        total_support_tickets_90d,
        open_rate_60d,
        active_days_last_14d,
        active_days_prior_14d,
        'at_risk_dormant' as segment_name,
        is_at_risk_dormant as is_in_segment
    from segmented
    where is_at_risk_dormant = true
    
    union all
    
    select
        customer_id,
        subscription_plan,
        subscription_status,
        total_logins_30d,
        days_since_last_activity,
        total_support_tickets_90d,
        open_rate_60d,
        active_days_last_14d,
        active_days_prior_14d,
        'upgrade_candidate' as segment_name,
        is_upgrade_candidate as is_in_segment
    from segmented
    where is_upgrade_candidate = true
    
    union all
    
    select
        customer_id,
        subscription_plan,
        subscription_status,
        total_logins_30d,
        days_since_last_activity,
        total_support_tickets_90d,
        open_rate_60d,
        active_days_last_14d,
        active_days_prior_14d,
        'winback_target' as segment_name,
        is_winback_target as is_in_segment
    from segmented
    where is_winback_target = true
    
    union all
    
    select
        customer_id,
        subscription_plan,
        subscription_status,
        total_logins_30d,
        days_since_last_activity,
        total_support_tickets_90d,
        open_rate_60d,
        active_days_last_14d,
        active_days_prior_14d,
        'engagement_declining' as segment_name,
        is_engagement_declining as is_in_segment
    from segmented
    where is_engagement_declining = true
)

select * from final
