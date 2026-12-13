SET TimeZone = 'UTC';
CREATE OR REPLACE VIEW ev AS SELECT * FROM 'data/bpi2019.parquet';

-- Q1. Distribución temporal: ¿dónde están los outliers?
SELECT year(time_timestamp) AS yr, COUNT(*) AS events,
       COUNT(DISTINCT concept_name) AS activities
FROM ev GROUP BY 1 ORDER BY 1;

-- Q2. ¿Qué actividades aparecen fuera de 2018?
SELECT concept_name, COUNT(*) AS events,
       MIN(time_timestamp) AS first_ts, MAX(time_timestamp) AS last_ts
FROM ev WHERE year(time_timestamp) <> 2018
GROUP BY 1 ORDER BY 2 DESC;

-- Q3. Impacto del filtro a nivel de CASO
WITH bad AS (
  SELECT DISTINCT case_concept_name FROM ev
  WHERE time_timestamp < '2018-01-01' OR time_timestamp >= '2019-02-01'
)
SELECT COUNT(*) AS cases_excluded,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(DISTINCT case_concept_name) FROM ev), 2) AS pct
FROM bad;

-- Q4. Categorías de flujo (el eje de conformance)
SELECT case_Item_Category, "case_GR-Based_Inv_Verif", case_Goods_Receipt,
       COUNT(DISTINCT case_concept_name) AS cases, COUNT(*) AS events
FROM ev GROUP BY ALL ORDER BY cases DESC;

-- Q5. Catálogo de actividades (las 42)
SELECT concept_name, COUNT(*) AS events,
       COUNT(DISTINCT case_concept_name) AS cases
FROM ev GROUP BY 1 ORDER BY 2 DESC;

-- Q6. Recursos: User vs org_resource y usuarios batch vs humanos
SELECT (User = org_resource) AS same_value, COUNT(*) FROM ev GROUP BY 1;
SELECT CASE WHEN User ILIKE 'batch%' THEN 'batch'
            WHEN User IS NULL OR User = 'NONE' THEN 'none'
            ELSE 'human' END AS user_type,
       COUNT(*) AS events
FROM ev GROUP BY 1;

-- Q7. Duplicados exactos (mismo caso, actividad y timestamp)
SELECT COUNT(*) AS dup_groups FROM (
  SELECT case_concept_name, concept_name, time_timestamp
  FROM ev GROUP BY ALL HAVING COUNT(*) > 1
);

-- Q8. Eventos simultáneos dentro de un caso (problema de ordenamiento)
SELECT COUNT(*) AS cases_with_ties FROM (
  SELECT case_concept_name FROM ev
  GROUP BY case_concept_name, time_timestamp HAVING COUNT(*) > 1
);
