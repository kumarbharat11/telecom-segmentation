-- active-only segments shouldn't have churned customers, winback should only have churned

select
    customer_id,
    segment_name,
    subscription_status
from {{ ref('mart_audience_segments') }}
where
    (segment_name in ('high_value_engaged', 'at_risk_dormant', 'upgrade_candidate', 'engagement_declining')
     and subscription_status != 'active')
    or (segment_name = 'winback_target' and subscription_status != 'churned')
