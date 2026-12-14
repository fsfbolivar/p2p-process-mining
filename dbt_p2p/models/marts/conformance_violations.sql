with m as (
    select
        case_key,
        min(event_time) filter (where activity = 'Create Purchase Order Item') as po_at,
        min(event_time) filter (where activity = 'Vendor creates invoice')     as first_vi,
        min(event_time) filter (where activity = 'Record Goods Receipt')       as first_gr,
        min(event_time) filter (where activity = 'Record Invoice Receipt')     as first_ir,
        min(event_time) filter (where activity = 'Remove Payment Block')       as first_unblock,
        min(event_time) filter (where activity = 'Clear Invoice')              as first_clear,
        max(event_time) filter (where activity = 'Change Price')               as last_price_change
    from {{ ref('activity_table') }}
    group by 1
),

j as (
    select m.*, c.item_category, c.net_value_eur, c.vendor_id, c.spend_area
    from m
    join {{ ref('case_table') }} c using (case_key)
),

rules as (
    -- C1: GR-based invoice verification → la factura no se registra antes de la recepción
    select case_key, 'C1' as rule_id, 'Invoice posted before goods receipt (GR-based IV)' as rule_name, 'high' as severity
    from j
    where item_category = '3-way match, invoice after GR'
      and first_ir is not null and (first_gr is null or first_ir < first_gr)

    union all
    -- C2: 3-way match → no se paga antes de recibir
    select case_key, 'C2', 'Paid before goods receipt', 'high'
    from j
    where item_category like '3-way match%'
      and first_clear is not null and (first_gr is null or first_clear < first_gr)

    union all
    -- C3: no se paga sin factura registrada (consignación exenta)
    select case_key, 'C3', 'Paid without invoice receipt', 'high'
    from j
    where item_category <> 'Consignment'
      and first_clear is not null and (first_ir is null or first_clear < first_ir)

    union all
    -- C4: cambio de precio después de registrar la factura (forzar el match)
    select case_key, 'C4', 'Price changed after invoice receipt', 'medium'
    from j
    where last_price_change is not null and first_ir is not null
      and last_price_change > first_ir

    union all
    -- C5: PO después de la factura (estricto: día anterior)
    select case_key, 'C5', 'After-the-fact PO (vendor invoice dated before PO)', 'medium'
    from j
    where first_vi < date_trunc('day', po_at)

    union all
    -- C6: consignación → no se espera factura
    select case_key, 'C6', 'Invoice posted on consignment item', 'medium'
    from j
    where item_category = 'Consignment' and first_ir is not null

    union all
    -- C7: bloqueo liberado antes de recibir la mercancía (override del control)
    select case_key, 'C7', 'Payment block released before goods receipt', 'high'
    from j
    where item_category like '3-way match%'
      and first_unblock is not null and (first_gr is null or first_unblock < first_gr)
)

select
    r.case_key, r.rule_id, r.rule_name, r.severity,
    j.item_category, j.vendor_id, j.spend_area, j.net_value_eur
from rules r
join j using (case_key)
