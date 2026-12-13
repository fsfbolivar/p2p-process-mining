select
    event_id,
    case_id, po_number, po_item,
    event_code                as requisition_event,   -- PR_CREATE, PR_RELEASE
    event_ts                  as event_date,
    user_id,
    user_type,
    cumulative_net_worth_eur  as amount_eur
from {{ ref('stg_bpi__events') }}
where erp_table = 'erp_requisition'
