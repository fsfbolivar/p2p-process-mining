ATTACH 'warehouse.duckdb' AS wh (READ_ONLY);
USE wh;

-- 1) Supuestos: explícitos y editables (validarlos con el cliente)
CREATE OR REPLACE TEMP TABLE assumptions AS
SELECT * FROM (VALUES
    ('min_per_manual_invoice_posting', 5.0,  'Minutes to manually post one invoice receipt'),
    ('min_per_block_release',          10.0, 'Minutes to investigate and release one payment block'),
    ('min_per_po_change',              8.0,  'Minutes per manual price/quantity change incl. coordination'),
    ('min_per_deleted_po',             10.0, 'Minutes wasted creating and deleting one PO item'),
    ('hours_per_fte_year',             1600.0, 'Productive hours per FTE per year'),
    ('target_invoice_automation',      0.50, 'Target share of invoices auto-posted (OCR / e-invoicing / ERS)'),
    ('target_block_reduction',         0.30, 'Reduction in payment blocks (timely GR posting + auto-release)'),
    ('target_change_reduction',        0.50, 'Reduction in PO changes (price/contract master data)'),
    ('target_deletion_reduction',      0.50, 'Reduction in created-then-deleted PO items'),
    ('price_leakage_off_contract',     0.05, 'Price premium on after-the-fact (off-contract) spend'),
    ('recovery_rate_price_changes',    0.01, 'Share of post-invoice price-change value recoverable')
) t(param, value, description);

SELECT * FROM assumptions;

CREATE OR REPLACE TEMP TABLE a AS
PIVOT (SELECT param, value FROM assumptions) ON param USING first(value);

-- 2) Volúmenes reales (el dataset cubre ~1 año de POs: 2018)
CREATE OR REPLACE TEMP TABLE vol AS
SELECT
    COUNT(*) FILTER (WHERE activity = 'Record Invoice Receipt' AND user_type = 'human') AS manual_invoice_postings,
    COUNT(*) FILTER (WHERE activity = 'Remove Payment Block'   AND user_type = 'human') AS manual_block_releases,
    COUNT(*) FILTER (WHERE activity IN ('Change Price', 'Change Quantity'))             AS po_changes,
    COUNT(*) FILTER (WHERE activity = 'Delete Purchase Order Item')                     AS deleted_po_items
FROM activity_table;

CREATE OR REPLACE TEMP TABLE val AS
SELECT
    (SELECT SUM(net_value_eur) FROM (SELECT DISTINCT case_key, net_value_eur
                                     FROM conformance_violations WHERE rule_id = 'C5')) AS after_the_fact_value,
    (SELECT SUM(net_value_eur) FROM (SELECT DISTINCT case_key, net_value_eur
                                     FROM conformance_violations WHERE rule_id = 'C4')) AS post_invoice_price_change_value;

-- 3) Palancas: capacidad (horas/FTE) separada de valor (EUR)
WITH levers AS (
    SELECT '1. Automate invoice posting' AS lever, 'capacity' AS type,
           v.manual_invoice_postings AS baseline,
           v.manual_invoice_postings * a.target_invoice_automation * a.min_per_manual_invoice_posting / 60 AS hours,
           NULL::DOUBLE AS eur
    FROM vol v, a
    UNION ALL
    SELECT '2. Reduce payment blocks', 'capacity', v.manual_block_releases,
           v.manual_block_releases * a.target_block_reduction * a.min_per_block_release / 60, NULL
    FROM vol v, a
    UNION ALL
    SELECT '3. Reduce PO price/quantity changes', 'capacity', v.po_changes,
           v.po_changes * a.target_change_reduction * a.min_per_po_change / 60, NULL
    FROM vol v, a
    UNION ALL
    SELECT '4. Reduce created-then-deleted POs', 'capacity', v.deleted_po_items,
           v.deleted_po_items * a.target_deletion_reduction * a.min_per_deleted_po / 60, NULL
    FROM vol v, a
    UNION ALL
    SELECT '5. Bring after-the-fact spend under contract', 'value', NULL,
           NULL, val.after_the_fact_value * a.price_leakage_off_contract
    FROM val, a
    UNION ALL
    SELECT '6. Review post-invoice price changes', 'value', NULL,
           NULL, val.post_invoice_price_change_value * a.recovery_rate_price_changes
    FROM val, a
)
SELECT lever, type, baseline,
       ROUND(hours)                                  AS hours_per_year,
       ROUND(hours / (SELECT hours_per_fte_year FROM a), 1) AS fte,
       ROUND(eur / 1e6, 2)                           AS eur_m
FROM levers
ORDER BY lever;
