with ev as (
    select * from {{ ref('activity_table') }}
),

agg as (
    select
        case_key,
        min(event_time)                                            as case_start,
        max(event_time)                                            as case_end,
        count(*)                                                   as event_count,
        count(*) filter (where is_rework)                          as rework_events,
        count(*) filter (where user_type = 'batch')                as batch_events,
        count(*) filter (where user_type = 'human')                as human_events,
        bool_or(activity = 'Create Purchase Requisition Item')     as has_requisition,
        bool_or(activity = 'Record Goods Receipt')                 as has_goods_receipt,
        bool_or(activity = 'Record Invoice Receipt')               as has_invoice_receipt,
        bool_or(activity = 'Clear Invoice')                        as has_clearing,
        bool_or(activity = 'Delete Purchase Order Item')           as is_deleted
    from ev
    group by 1
)

select
    p.case_id                                       as case_key,
    p.po_number, p.po_item,
    p.vendor_id, p.vendor_name, p.company_code,
    p.document_type, p.item_type, p.item_category,
    p.spend_area, p.sub_spend_area, p.spend_classification,
    p.is_gr_based_iv, p.requires_goods_receipt,
    p.net_value_eur,
    a.* exclude (case_key),
    date_diff('day', a.case_start, a.case_end)      as throughput_days
from {{ ref('erp_po_item') }} p
join agg a on a.case_key = p.case_id
