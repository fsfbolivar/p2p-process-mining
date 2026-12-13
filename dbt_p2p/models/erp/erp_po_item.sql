select
    event_id,
    case_id, po_number, po_item,
    vendor_id, vendor_name, company_code, document_type, item_type,
    item_category, spend_area, sub_spend_area, spend_classification,
    source_system, purch_doc_category, is_gr_based_iv, requires_goods_receipt,
    event_ts                  as created_at,
    user_id                   as created_by,
    user_type,
    cumulative_net_worth_eur  as net_value_eur
from {{ ref('stg_bpi__events') }}
where event_code = 'PO_ITEM_CREATE'
