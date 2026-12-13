select
    event_id,
    case_id, po_number, po_item,
    event_code                as srm_status,
    event_ts                  as status_at,
    user_id,
    user_type,
    cumulative_net_worth_eur  as amount_eur
from {{ ref('stg_bpi__events') }}
where erp_table = 'erp_srm_status'
