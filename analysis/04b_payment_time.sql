SET TimeZone = 'UTC';
ATTACH 'warehouse.duckdb' AS wh (READ_ONLY);
USE wh;

CREATE OR REPLACE TEMP VIEW milestones AS
SELECT case_key,
       MIN(event_time) FILTER (WHERE activity = 'Record Invoice Receipt') AS ir_at,
       MAX(event_time) FILTER (WHERE activity = 'Clear Invoice')          AS clear_at
FROM activity_table
GROUP BY 1;

-- P3b. Tiempo de pago limpio: ítems con exactamente 1 registro de factura y 1 compensación
WITH single AS (
    SELECT case_key FROM activity_table GROUP BY 1
    HAVING COUNT(*) FILTER (WHERE activity = 'Record Invoice Receipt') = 1
       AND COUNT(*) FILTER (WHERE activity = 'Clear Invoice') = 1
)
SELECT CASE WHEN d <= 7  THEN 'a. 0-7d'
            WHEN d <= 25 THEN 'b. 8-25d'
            WHEN d <= 35 THEN 'c. 26-35d (≈ net 30)'
            WHEN d <= 55 THEN 'd. 36-55d'
            WHEN d <= 65 THEN 'e. 56-65d (≈ net 60)'
            ELSE 'f. >65d' END AS bucket,
       COUNT(*) AS cases,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct
FROM (SELECT date_diff('day', m.ir_at, m.clear_at) AS d
      FROM milestones m
      JOIN single USING (case_key)
      JOIN case_table c USING (case_key)
      WHERE c.item_category = '3-way match, invoice before GR'
        AND m.clear_at >= m.ir_at)
GROUP BY 1 ORDER BY 1;

