-- open rate should always be between 0 and 1

select
    customer_id,
    open_rate_60d
from {{ ref('int_customer_engagement_metrics') }}
where open_rate_60d < 0
   or open_rate_60d > 1.0
