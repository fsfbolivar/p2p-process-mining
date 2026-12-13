select
    event_id                  as movement_id,
    case_id, po_number, po_item,
    event_code                as movement_type,   -- 101 entrada, 102 reversa, SES hoja de servicio
    event_ts                  as posted_at,
    user_id                   as posted_by,
    user_type,
    cumulative_net_worth_eur  as amount_eur
from {{ ref('stg_bpi__events') }}
where erp_table = 'erp_goods_movement'
