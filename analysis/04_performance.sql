SET TimeZone = 'UTC';
ATTACH 'warehouse.duckdb' AS wh (READ_ONLY);
USE wh;

-- Hitos por caso (equivale a PU_FIRST / FIRST_OCCURRENCE de PQL)
CREATE OR REPLACE TEMP VIEW milestones AS
SELECT case_key,
       MIN(event_time) FILTER (WHERE activity = 'Create Purchase Order Item') AS po_at,
       MIN(event_time) FILTER (WHERE activity = 'Vendor creates invoice')     AS vi_at,
       MIN(event_time) FILTER (WHERE activity = 'Record Goods Receipt')       AS gr_at,
       MIN(event_time) FILTER (WHERE activity = 'Record Invoice Receipt')     AS ir_at,
       MIN(event_time) FILTER (WHERE activity = 'Remove Payment Block')       AS unblock_at,
       MAX(event_time) FILTER (WHERE activity = 'Clear Invoice')              AS clear_at
FROM activity_table
GROUP BY 1;

-- P1. Throughput PO → Clear, solo casos cerrados, por categoría
SELECT c.item_category, COUNT(*) AS closed_cases,
       ROUND(MEDIAN(date_diff('hour', m.po_at, m.clear_at) / 24.0), 1)              AS median_days,
       ROUND(QUANTILE_CONT(date_diff('hour', m.po_at, m.clear_at) / 24.0, 0.9), 1) AS p90_days
FROM case_table c JOIN milestones m USING (case_key)
WHERE c.has_clearing AND m.po_at IS NOT NULL
GROUP BY 1 ORDER BY 2 DESC;

-- P2. Tiempo por segmento (dónde se va el tiempo)
WITH seg AS (
    SELECT case_key, '1. PO → Goods receipt'                 AS segment, date_diff('hour', po_at, gr_at) / 24.0      AS days FROM milestones
    UNION ALL SELECT case_key, '2. Vendor invoice → Invoice receipt (AP lag)', date_diff('hour', vi_at, ir_at) / 24.0 FROM milestones
    UNION ALL SELECT case_key, '3. Goods receipt → Invoice receipt',           date_diff('hour', gr_at, ir_at) / 24.0 FROM milestones
    UNION ALL SELECT case_key, '4. Invoice receipt → Payment block removed',   date_diff('hour', ir_at, unblock_at) / 24.0 FROM milestones
    UNION ALL SELECT case_key, '5. Invoice receipt → Clearing (payment)',      date_diff('hour', ir_at, clear_at) / 24.0 FROM milestones
)
SELECT segment, COUNT(days) AS cases,
       ROUND(MEDIAN(days), 1)              AS median_days,
       ROUND(QUANTILE_CONT(days, 0.9), 1)  AS p90_days
FROM seg JOIN case_table c USING (case_key)
WHERE c.item_category = '3-way match, invoice before GR' AND days >= 0
GROUP BY 1 ORDER BY 1;

-- P3. ¿El mes de IR → pago son términos de pago? Si lo son, se agrupa cerca de 30/60 días
SELECT CASE WHEN d <= 7  THEN 'a. 0-7d'
            WHEN d <= 25 THEN 'b. 8-25d'
            WHEN d <= 35 THEN 'c. 26-35d (≈ net 30)'
            WHEN d <= 55 THEN 'd. 36-55d'
            WHEN d <= 65 THEN 'e. 56-65d (≈ net 60)'
            ELSE 'f. >65d' END AS bucket,
       COUNT(*) AS cases, ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct
FROM (SELECT date_diff('day', ir_at, clear_at) AS d
      FROM milestones m JOIN case_table c USING (case_key)
      WHERE c.item_category = '3-way match, invoice before GR' AND clear_at >= ir_at)
GROUP BY 1 ORDER BY 1;

-- P4. Bloqueos de pago: cuántos, cuánto valor y cuánto tiempo
SELECT COUNT(*) AS blocked_cases,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM case_table
                                 WHERE item_category = '3-way match, invoice before GR'), 1) AS pct_cases,
       ROUND(SUM(c.net_value_eur) / 1e6, 1)                         AS value_meur,
       ROUND(MEDIAN(date_diff('hour', m.ir_at, m.unblock_at) / 24.0), 1) AS median_days_blocked
FROM case_table c JOIN milestones m USING (case_key)
WHERE c.item_category = '3-way match, invoice before GR' AND m.unblock_at IS NOT NULL;

-- P5. Tasa de automatización por actividad (volumen alto)
SELECT activity, COUNT(*) AS events,
       ROUND(100.0 * COUNT(*) FILTER (WHERE user_type = 'batch')
             / NULLIF(COUNT(*) FILTER (WHERE user_type IN ('batch','human')), 0), 1) AS automation_pct
FROM activity_table
GROUP BY 1 HAVING COUNT(*) > 10000
ORDER BY events DESC;

-- P6. Cuello de botella por segmento de negocio: AP lag por spend area
SELECT c.spend_area, COUNT(*) AS cases,
       ROUND(MEDIAN(date_diff('day', m.vi_at, m.ir_at)), 1) AS median_ap_lag_days
FROM milestones m JOIN case_table c USING (case_key)
WHERE c.item_category = '3-way match, invoice before GR' AND m.ir_at >= m.vi_at
GROUP BY 1 HAVING COUNT(*) > 2000
ORDER BY median_ap_lag_days DESC LIMIT 10;
