{{
    config(
        materialized='view'
    )
}}

-- per-customer engagement metrics for segmentation
-- reference_date defaults to 2025-07-03 (synthetic data cutoff); override with current_date in prod

{% set reference_date = var('reference_date', '2025-07-03') %}

with customers as (
    select * from {{ ref('stg_customers') }}
),

product_events as (
    select * from {{ ref('stg_product_events') }}
),

campaign_interactions as (
    select * from {{ ref('stg_campaign_interactions') }}
),

-- logins in last 30 days
logins_30d as (
    select
        customer_id,
        count(*) as total_logins_30d
    from product_events
    where event_type = 'login'
        and event_date >= cast('{{ reference_date }}' as date) - interval '30 days'
        and event_date <= cast('{{ reference_date }}' as date)
    group by customer_id
),

-- days since last activity
last_activity as (
    select
        customer_id,
        max(event_date) as last_activity_date,
        datediff('day', max(event_date), cast('{{ reference_date }}' as date)) as days_since_last_activity
    from product_events
    group by customer_id
),

-- support tickets in last 90 days
support_tickets_90d as (
    select
        customer_id,
        count(*) as total_support_tickets_90d
    from product_events
    where event_type = 'support_ticket'
        and event_date >= cast('{{ reference_date }}' as date) - interval '90 days'
        and event_date <= cast('{{ reference_date }}' as date)
    group by customer_id
),

-- campaign open rate (opens / delivered) over last 60 days
campaign_metrics_60d as (
    select
        customer_id,
        count(case when interaction_type = 'delivered' then 1 end) as delivered_count_60d,
        count(case when interaction_type = 'opened' then 1 end) as opened_count_60d,
        case
            when count(case when interaction_type = 'delivered' then 1 end) > 0
            then least(
                cast(count(case when interaction_type = 'opened' then 1 end) as double)
                / cast(count(case when interaction_type = 'delivered' then 1 end) as double),
                1.0
            )
            else 0.0
        end as open_rate_60d
    from campaign_interactions
    where interaction_date >= cast('{{ reference_date }}' as date) - interval '60 days'
        and interaction_date <= cast('{{ reference_date }}' as date)
    group by customer_id
),

-- active days in last 14 days
active_days_14d as (
    select
        customer_id,
        count(distinct event_date) as active_days_last_14d
    from product_events
    where event_date >= cast('{{ reference_date }}' as date) - interval '14 days'
        and event_date <= cast('{{ reference_date }}' as date)
    group by customer_id
),

-- active days in the prior 14d window (days 15-28 ago), for decline comparison
active_days_prior_14d as (
    select
        customer_id,
        count(distinct event_date) as active_days_prior_14d
    from product_events
    where event_date >= cast('{{ reference_date }}' as date) - interval '28 days'
        and event_date < cast('{{ reference_date }}' as date) - interval '14 days'
    group by customer_id
),

-- was active 30-60 days ago? (for at_risk_dormant)
active_30_60d_ago as (
    select
        customer_id,
        count(distinct event_date) as active_days_30_60d_ago
    from product_events
    where event_date >= cast('{{ reference_date }}' as date) - interval '60 days'
        and event_date < cast('{{ reference_date }}' as date) - interval '30 days'
    group by customer_id
),

-- pre-churn campaign engagement for winback targeting
pre_churn_campaign_metrics as (
    select
        ci.customer_id,
        count(case when ci.interaction_type = 'delivered' then 1 end) as pre_churn_delivered,
        count(case when ci.interaction_type = 'opened' then 1 end) as pre_churn_opened,
        case
            when count(case when ci.interaction_type = 'delivered' then 1 end) > 0
            then least(
                cast(count(case when ci.interaction_type = 'opened' then 1 end) as double)
                / cast(count(case when ci.interaction_type = 'delivered' then 1 end) as double),
                1.0
            )
            else 0.0
        end as pre_churn_open_rate
    from campaign_interactions ci
    inner join customers c on ci.customer_id = c.customer_id
    where c.subscription_status = 'churned'
        and ci.interaction_date < c.status_change_date
    group by ci.customer_id
),

-- bring it all together
final as (
    select
        c.customer_id,
        c.subscription_plan,
        c.subscription_status,
        c.status_change_date,
        c.signup_date,
        
        -- logins
        coalesce(l.total_logins_30d, 0) as total_logins_30d,
        
        -- activity
        la.last_activity_date,
        coalesce(la.days_since_last_activity, 999) as days_since_last_activity,
        
        -- support
        coalesce(st.total_support_tickets_90d, 0) as total_support_tickets_90d,
        
        -- campaigns
        coalesce(cm.delivered_count_60d, 0) as delivered_count_60d,
        coalesce(cm.opened_count_60d, 0) as opened_count_60d,
        coalesce(cm.open_rate_60d, 0.0) as open_rate_60d,
        
        -- active days
        coalesce(ad14.active_days_last_14d, 0) as active_days_last_14d,
        coalesce(adp14.active_days_prior_14d, 0) as active_days_prior_14d,
        
        -- at-risk signals
        coalesce(a3060.active_days_30_60d_ago, 0) as active_days_30_60d_ago,
        
        -- pre-churn (only matters for churned customers)
        coalesce(pcm.pre_churn_open_rate, 0.0) as pre_churn_open_rate

    from customers c
    left join logins_30d l on c.customer_id = l.customer_id
    left join last_activity la on c.customer_id = la.customer_id
    left join support_tickets_90d st on c.customer_id = st.customer_id
    left join campaign_metrics_60d cm on c.customer_id = cm.customer_id
    left join active_days_14d ad14 on c.customer_id = ad14.customer_id
    left join active_days_prior_14d adp14 on c.customer_id = adp14.customer_id
    left join active_30_60d_ago a3060 on c.customer_id = a3060.customer_id
    left join pre_churn_campaign_metrics pcm on c.customer_id = pcm.customer_id
)

select * from final
