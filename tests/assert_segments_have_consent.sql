-- every customer in a segment must have marketing consent

select
    mas.customer_id,
    mas.segment_name
from {{ ref('mart_audience_segments') }} mas
left join {{ ref('int_marketing_consent') }} mc 
    on mas.customer_id = mc.customer_id
where mc.customer_id is null
