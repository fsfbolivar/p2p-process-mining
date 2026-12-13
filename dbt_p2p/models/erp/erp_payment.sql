select
    event_id,
    case_id, po_number, po_item,
    event_code                as payment_event,   -- PAY_BLOCK_SET, PAY_BLOCK_REMOVE, CLEAR
    event_ts,
    user_id,
    user_type,
    cumulative_net_worth_eur  as amount_eur
from {{ ref('stg_bpi__events') }}
where erp_table = 'erp_payment'
