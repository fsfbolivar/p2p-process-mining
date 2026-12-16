# Mapping this project to Celonis

This project was built with open-source tools (DuckDB, dbt, pm4py). Every step has a
direct counterpart in a Celonis implementation. This document maps them, so the
analysis can be read in Celonis terms and reproduced on the platform.

> PQL snippets are written against this project's tables (`activity_table`,
> `case_table`) and follow the syntax in the Celonis PQL documentation. Table and
> column names would change in a real data model.

---

## 1. Project lifecycle

| Phase | This project | Celonis |
|---|---|---|
| Scoping | Case = PO item; focus flow "3-way match, invoice before GR" | Use-case definition, case notion (or object types in OCPM) |
| Data requirements | `activity_catalog.csv`: activity → ERP table → event code | Activity definition workshop with business and IT |
| Extraction | XES → Parquet (one-off) | **Data Integration**: data connection / extractor (e.g. SAP over RFC), full load + **delta loads** |
| Transformation | dbt: staging → ERP-style tables → marts | **Data Jobs** with SQL transformations in a **Data Pool** |
| Data model | `activity_table` + `case_table` (+ `conformance_violations`) | **Data Model**: activity table, case table, foreign keys |
| Validation | dbt tests + reconciliation test (no event lost or duplicated) | Data validation against source-system reports with key users |
| Analysis | pm4py + SQL | **Studio**: Views, Process Explorer, Variant Explorer, Conformance Checker |
| Business case | `06_impact.sql` (volumes × explicit assumptions) | Value framework / value calculators in apps |
| Action | Recommendations | **Action Flows**, task apps and alerts that act on cases |

---

## 2. Data model

| This project | Celonis (case-centric) | Notes |
|---|---|---|
| `activity_table.case_key` | `_CASE_KEY` | Join key to the case table |
| `activity_table.activity` | `ACTIVITY_EN` | Activity name |
| `activity_table.event_time` | `EVENTTIME` | Must be a DATETIME |
| `activity_table.sort_order` | `_SORTING` | Breaks timestamp ties; needed for correct edges |
| `activity_table.user_type` | `USER_TYPE` | Basis for the automation-rate KPI |
| `case_table` | Case table (e.g. the PO item table) | Case attributes: vendor, spend area, value, flags |
| ERP-style tables (`erp_po_item`, `erp_goods_movement`, `erp_invoice`, ...) | Extracted source tables (EKPO, MSEG, RBKP/RSEG, BSAK, CDHDR/CDPOS) | The P2P connector builds the activity table with one statement per activity from these tables |
| `activity_catalog` seed | Activity mapping / transformation logic | Single source of truth for codes, order and flags |

**Object-centric (OCPM).** Celonis now also models processes as **objects and events**.
Instead of one case notion, purchase orders, items, goods receipts, invoices and payments
are separate object types linked by relationships, and an event can relate to several
objects. That solves the main limitation of this project: one invoice covering several
PO items (convergence) is counted once per item here.

---

## 3. Analysis components

| Question | This project | Celonis |
|---|---|---|
| What does the process look like? | `discovery.py`: frequency and performance DFG | **Process Explorer** (activity and connection sliders) |
| How many ways does it run? | `variants.py`: variant Pareto, happy path | **Variant Explorer** |
| Does it follow the target process? | `conformance.py`: token replay vs. reference model | **Conformance Checker**: target BPMN, conformance rate, violations, **allowlisting** of accepted deviations |
| Which business rules are broken? | `conformance_violations` dbt model (C1–C7) | KPIs / filters with `MATCH_PROCESS_REGEX`, `MATCH_PROCESS`, `PROCESS EQUALS` |
| Where is the time spent? | Milestone KPIs in `04_performance.sql` | `CALC_THROUGHPUT` KPIs, throughput-time components |
| How much rework? | Activities outside the reference model (18.6%) | `CALC_REWORK`, rework KPIs |
| What is it worth? | `06_impact.sql` | Value framework / calculators |

**A point that matters in both tools:** edge durations in a directly-follows graph
(Process Explorer) only measure *direct* successions. Milestone-based throughput
KPIs measure first occurrence to first occurrence, so they can differ. In this
project the invoice-posting lag is 4 days on the DFG edge and 9.7 days as a milestone KPI.

---

## 4. SQL → PQL

### Throughput time between milestones

SQL (this project):
```sql
MEDIAN(date_diff('hour', po_at, clear_at) / 24.0)
-- po_at    = MIN(event_time) FILTER (WHERE activity = 'Create Purchase Order Item')
-- clear_at = MAX(event_time) FILTER (WHERE activity = 'Clear Invoice')
```

PQL:
```
MEDIAN(
  CALC_THROUGHPUT(
    FIRST_OCCURRENCE['Create Purchase Order Item'] TO LAST_OCCURRENCE['Clear Invoice'],
    REMAP_TIMESTAMPS("activity_table"."event_time", DAYS)
  )
)
```

### Variant

SQL: `string_agg(activity, ' → ' ORDER BY event_time, sort_order)` per case.
PQL: `VARIANT("activity_table"."activity")`.

### Per-case aggregation from the activity table (pull-up)

SQL: `COUNT(*) FILTER (WHERE activity = 'Change Price') ... GROUP BY case_key`.
PQL:
```
PU_COUNT("case_table", "activity_table"."activity",
         "activity_table"."activity" = 'Change Price')
```

### Rule C2: paid before goods receipt

SQL (this project): first `Clear Invoice` earlier than the first `Record Goods Receipt`,
or no goods receipt at all.

PQL (flag per case):
```
MATCH_PROCESS_REGEX(
  "activity_table"."activity",
  ^ ( [! 'Record Goods Receipt'] ) * >> 'Clear Invoice'
)
```
Returns 1 for cases where a payment happens before any goods receipt.

### After-the-fact PO (rule C5)

```
MATCH_PROCESS_REGEX(
  "activity_table"."activity",
  'Vendor creates invoice' >> ( ANY ) * >> 'Create Purchase Order Item'
)
```
As in this project, the result has to be checked for date-only timestamps before it is
reported: same-day cases are ambiguous.

### Automation rate

SQL: `COUNT(*) FILTER (WHERE user_type = 'batch') / COUNT(*) FILTER (WHERE user_type IN ('batch','human'))`.
PQL:
```
SUM(CASE WHEN "activity_table"."user_type" = 'batch' THEN 1.0 ELSE 0.0 END)
/ SUM(CASE WHEN "activity_table"."user_type" IN ('batch', 'human') THEN 1.0 ELSE 0.0 END)
```

---

## 5. Vocabulary cheat sheet

| Term | Meaning |
|---|---|
| Case / case key | One process instance (here: one PO item) |
| Activity table / event log | One row per event: case, activity, timestamp, attributes |
| Happy path | Most frequent variant that follows the target process |
| Variant | Exact sequence of activities in a case |
| Throughput time | Time between two milestones of a case |
| Rework | Repeated or corrective activities (changes, cancellations) |
| Conformance rate | Share of cases that fit the target model |
| Fitness / precision | Can the model replay the log / does it allow much more than the log shows |
| Allowlisting | Accepting a deviation as valid business behavior in the Conformance Checker |
| Automation rate | Share of activities executed by batch/system users |
| Right-censoring | Open cases that have not finished yet; exclude them from throughput and conformance |
| Data Pool / Data Job | Container for extracted data / scheduled extraction and transformation |
| Knowledge Model | Reusable layer of KPIs, filters and attributes used by Views and apps |
| OCPM | Object-centric process mining: objects + events instead of a single case notion |
