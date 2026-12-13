with events as (
    select event_id, case_id, requisition_event as event_code, event_date as event_ts,
           user_id, user_type, amount_eur
    from {{ ref('erp_requisition') }}
    union all
    select event_id, case_id, srm_status, status_at, user_id, user_type, amount_eur
    from {{ ref('erp_srm_status') }}
    union all
    select event_id, case_id, 'PO_ITEM_CREATE', created_at, created_by, user_type, net_value_eur
    from {{ ref('erp_po_item') }}
    union all
    select event_id, case_id, change_type, changed_at, changed_by, user_type, value_after_eur
    from {{ ref('erp_po_change') }}
    union all
    select movement_id, case_id, movement_type, posted_at, posted_by, user_type, amount_eur
    from {{ ref('erp_goods_movement') }}
    union all
    select event_id, case_id, invoice_event, document_or_posting_ts, user_id, user_type, amount_eur
    from {{ ref('erp_invoice') }}
    union all
    select event_id, case_id, payment_event, event_ts, user_id, user_type, amount_eur
    from {{ ref('erp_payment') }}
)

select
    e.case_id                                  as case_key,     -- Celonis: _CASE_KEY
    c.activity                                 as activity,     -- Celonis: ACTIVITY_EN
    e.event_ts                                 as event_time,   -- Celonis: EVENTTIME
    row_number() over (
        partition by e.case_id
        order by e.event_ts, c.activity_rank, e.event_id
    )                                          as sort_order,   -- Celonis: _SORTING (desempate)
    e.event_id,
    e.event_code,
    c.stage,
    c.is_rework,
    e.user_id,
    e.user_type,
    e.amount_eur
from events e
join {{ ref('activity_catalog') }} c
  on c.event_code = e.event_code
