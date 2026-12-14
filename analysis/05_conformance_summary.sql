ATTACH 'warehouse.duckdb' AS wh (READ_ONLY);
USE wh;

WITH totals AS (
    SELECT item_category, COUNT(*) AS category_cases FROM case_table GROUP BY 1
)
SELECT v.rule_id, v.rule_name, v.severity, v.item_category,
       COUNT(DISTINCT v.case_key)                                       AS cases,
       ROUND(100.0 * COUNT(DISTINCT v.case_key) / t.category_cases, 2)  AS pct_of_category,
       ROUND(SUM(v.net_value_eur) / 1e6, 1)                             AS value_meur
FROM conformance_violations v
JOIN totals t USING (item_category)
GROUP BY v.rule_id, v.rule_name, v.severity, v.item_category, t.category_cases
ORDER BY v.rule_id, cases DESC;

-- ¿Qué porcentaje de casos viola al menos una regla de severidad alta?
SELECT ROUND(100.0 * COUNT(DISTINCT case_key) / (SELECT COUNT(*) FROM case_table), 2) AS pct_cases_high_severity
FROM conformance_violations WHERE severity = 'high';
