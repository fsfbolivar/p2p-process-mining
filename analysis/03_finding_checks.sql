SET TimeZone = 'UTC';
ATTACH 'warehouse.duckdb' AS wh (READ_ONLY);
USE wh;

WITH f AS (
    SELECT case_key,
           MIN(event_time) FILTER (WHERE activity = 'Vendor creates invoice')     AS vendor_invoice_date,
           MIN(event_time) FILTER (WHERE activity = 'Create Purchase Order Item') AS po_created_at
    FROM activity_table
    GROUP BY 1
)
SELECT
    COUNT(*) FILTER (WHERE vendor_invoice_date < po_created_at)                          AS before_po_incl_same_day,
    COUNT(*) FILTER (WHERE vendor_invoice_date < date_trunc('day', po_created_at))       AS before_po_strict,
    ROUND(SUM(c.net_value_eur) FILTER (
          WHERE vendor_invoice_date < date_trunc('day', po_created_at)) / 1e6, 1)        AS value_meur_strict,
    MEDIAN(date_diff('day', vendor_invoice_date, po_created_at)) FILTER (
          WHERE vendor_invoice_date < date_trunc('day', po_created_at))                  AS median_days_before
FROM f
JOIN case_table c USING (case_key)
WHERE c.item_category = '3-way match, invoice before GR';
