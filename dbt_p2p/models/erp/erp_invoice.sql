select
    event_id,
    case_id, po_number, po_item,
    event_code                as invoice_event,          -- VENDOR_INVOICE, IR_POST, IR_CANCEL...
    event_ts                  as document_or_posting_ts,
    is_date_only              as is_vendor_document_date, -- true = fecha del proveedor, false = registro en sistema
    user_id,
    user_type,
    cumulative_net_worth_eur  as amount_eur
from {{ ref('stg_bpi__events') }}
where erp_table = 'erp_invoice'
