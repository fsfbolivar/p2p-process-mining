select
    event_id,
    case_id, po_number, po_item,
    event_code                as change_type,       -- CHG_PRICE, CHG_QTY, PO_RELEASE, OC_RECEIVE...
    event_ts                  as changed_at,
    user_id                   as changed_by,
    user_type,
    cumulative_net_worth_eur  as value_after_eur
from {{ ref('stg_bpi__events') }}
where erp_table = 'erp_po_change'
