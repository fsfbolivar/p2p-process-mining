SET TimeZone = 'UTC';
CREATE OR REPLACE VIEW ev AS SELECT * FROM 'data/bpi2019.parquet';

-- Q9. ¿Qué actividades son "solo fecha"? (hora local 00:00 o 23:59)
SELECT concept_name, COUNT(*) AS events,
       ROUND(100.0 * AVG(CASE WHEN strftime(time_timestamp AT TIME ZONE 'Europe/Amsterdam', '%H:%M')
                              IN ('00:00','23:59') THEN 1 ELSE 0 END), 1) AS pct_date_only
FROM ev GROUP BY 1 HAVING pct_date_only > 5 ORDER BY 3 DESC;

-- Q10. ¿En qué actividades están los duplicados exactos?
SELECT concept_name, COUNT(*) AS dup_groups, SUM(n) AS events_in_dups
FROM (SELECT case_concept_name, concept_name, time_timestamp, COUNT(*) AS n
      FROM ev GROUP BY ALL HAVING COUNT(*) > 1)
GROUP BY 1 ORDER BY 2 DESC LIMIT 10;

-- Q11. ¿Qué actividades no tienen usuario?
SELECT concept_name, COUNT(*) AS events
FROM ev WHERE User IS NULL OR User = 'NONE'
GROUP BY 1 ORDER BY 2 DESC LIMIT 10;

-- Q12. Filtro corregido: ventana 2017-01-01 a la extracción
WITH bad AS (
  SELECT DISTINCT case_concept_name FROM ev
  WHERE time_timestamp < '2017-01-01' OR time_timestamp >= '2019-01-19'
)
SELECT case_Item_Category, COUNT(DISTINCT case_concept_name) AS cases_excluded
FROM ev WHERE case_concept_name IN (SELECT case_concept_name FROM bad)
GROUP BY 1 ORDER BY 2 DESC;
