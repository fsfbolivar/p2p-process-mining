# Purchase-to-Pay Process Mining: BPI Challenge 2019

An end-to-end process mining engagement on a real purchase-to-pay (P2P) process.
It covers the event log built from ERP-style source tables in SQL, process discovery,
variant and performance analysis, conformance checking, and quantified recommendations.

**Data:** 1.6M events · 251,646 purchase order items · 42 activities · one year of
purchasing at a multinational coatings and paints company (BPI Challenge 2019).
**Stack:** DuckDB · dbt · pm4py · Python · SQL.

---

## Executive summary

- **The hard 3-way-match controls work.** Fewer than 0.5% of items break a
  high-severity rule (paid before goods receipt, paid without an invoice, payment
  block released before goods receipt). On closed items, **86.5–93.1%** conform to the
  reference process model.
- **The opportunity is efficiency, not compliance.** **24% of items (€225M) go
  through a payment block**, invoice posting is **96% manual**, and **18.6% of items**
  contain rework (price/quantity changes, cancellations, deletions).
- **The bottleneck has an owner.** The median time to post an invoice is
  **22 days in Trading & End Products** and **16 days in Sales**, against **5 days**
  in Packaging and CAPEX. The same task takes 3–4x longer depending on who buys.
- **Soft-control discipline carries real value.** **€79.6M** of PO price changes
  were made *after* the invoice was posted, and **€41.2M** of spend was ordered
  after the vendor had already invoiced (after-the-fact POs).
- **Estimated impact:** about **8.9 FTE per year** of capacity released, mostly
  through invoice automation (5.7 FTE), plus illustrative value levers of about €2.9M.
  Every assumption is explicit and editable.

---

## The business question

The process owner asked two questions:
1. **Compliance:** are purchase order items matched correctly (order, goods
   receipt, invoice) before payment?
2. **Efficiency:** where does time go between the purchase order and the payment,
   and what slows it down?

The analysis focuses on the **"3-way match, invoice before GR"** flow
(220,946 items, 88% of volume). Rule-based conformance covers all four flows.

---

## Approach

```mermaid
flowchart LR
    A[BPI 2019 XES] --> B[Parquet]
    B --> C[stg_bpi__events<br/>cleaning & data-quality decisions]
    C --> D[ERP-style tables<br/>EKPO · MSEG · RBKP · BSAK · CDPOS analogues]
    D --> E[activity_table<br/>case_table]
    E --> F[conformance_violations<br/>rule-based, dbt model]
    E --> G[pm4py<br/>discovery · variants · token replay]
    F --> H[Findings & impact model]
    G --> H
```

1. **Event log built in SQL (dbt + DuckDB).** The public event log is decomposed
   into ERP-style source tables (purchase order items, goods movements with SAP
   movement types 101/102, invoices, payments, change log). The activity and case
   tables are then rebuilt from those tables, one statement per source table, the
   same way an SAP P2P connector builds them. A reconciliation test guarantees that
   no event is lost or duplicated.
   *Note: the source tables are derived from the public event log to simulate an
   ERP extraction.*
2. **Discovery and variants (pm4py):** directly-follows graphs (frequency and
   performance), Inductive Miner, and variant analysis with consecutive repeats collapsed.
3. **Performance (SQL):** milestone-based KPIs (first PO → first goods receipt →
   invoice → payment) on closed items, segmented by spend area.
4. **Conformance, two independent methods:**
   - **Rule-based:** seven business rules (C1–C7) as a dbt model, one row per violation.
   - **Model-based:** token replay against a hand-built reference model, followed by
     a deviation taxonomy that separates real deviations from open items, deleted
     items and timestamp artifacts.
5. **Impact model (SQL):** real volumes multiplied by explicit, client-editable
   assumptions. Capacity (hours/FTE) is kept separate from value at risk (EUR).

---

## Key findings

### 1. A few variants carry most of the volume

![Variant Pareto](reports/figures/fig1_variant_pareto.png)

- **7,492 variants**, but **36 cover 80% of items**.
- **Happy path** (PO → vendor invoice → goods receipt → invoice posted → payment):
  **25.7% of items**.
- Inductive Miner places the goods receipt **in parallel** with the invoice branch.
  It recovered the business rule of this flow, where the invoice may arrive before
  the goods, directly from the data.

| Unfiltered (39 activities) | Filtered to the main flow |
|---|---|
| ![Spaghetti](reports/figures/dfg_01_full_spaghetti.svg) | ![DFG](reports/figures/dfg_02_frequency_filtered.svg) |

### 2. Where the time goes

![Time by segment](reports/figures/fig2_time_by_segment.png)

- **End-to-end PO → payment: 77 days median** (p90: 128) on closed items.
- **Invoice posting lag: 9.7 days median** (p90: 44) from the vendor's invoice date.
- **Invoice posted → payment: 43.5 days.** This is *not* called a bottleneck: payments
  show no clustering at net-30/60, and the log has no payment terms. Separating late
  payment from long terms requires the vendor payment terms (SAP field `ZTERM`) and the
  baseline date per invoice.

### 3. The bottleneck has an owner

![AP lag by spend area](reports/figures/fig3_ap_lag_by_spend_area.png)

Trading & End Products and Sales post invoices **3–4x slower** than Packaging and
CAPEX. Trading & End Products is also the **least conformant** area (53% raw fit vs.
72% for Packaging). The efficiency and conformance signals point to the same place.

### 4. Payment blocks are the largest source of manual work

- **53,604 items (24.3%), €224.6M**, go through *Remove Payment Block*.
- Median 6 days blocked (p90: 58). 73% of releases are manual.

### 5. Conformance: hard controls hold, soft controls leak value

**Rule-based checks (all flows):**

| Rule | Description | Items | Value |
|---|---|---:|---:|
| C1 | Invoice posted before goods receipt (GR-based invoice verification) | **0** | – |
| C2 | Paid before goods receipt | 655 | €1.8M |
| C3 | Paid without invoice receipt | 408 | €0.3M |
| C7 | Payment block released before goods receipt | 557 | €2.4M |
| C4 | **Price changed after invoice receipt** | 2,370 | **€79.6M** |
| C5 | **After-the-fact PO** (vendor invoice dated before the PO) | 3,619 | **€41.2M** |
| C6 | Invoice posted on a consignment item | **0** | – |

58% of 2-way-match items are after-the-fact POs: that flow is being used to
regularize purchases that were already made.

**Model-based conformance (token replay):**

![Conformance taxonomy](reports/figures/fig4_conformance_taxonomy.png)

- Raw fitness says **68%** of items conform. That number is misleading: **18%** of items
  were still open at extraction and **4%** were deleted POs.
- **On closed, non-deleted items: 86.5% conform** (93.1% excluding same-day timestamp
  ambiguity). Precision 0.998.
- The remaining real deviations (4.2% of items) include *PO → payment* with no goods
  receipt or invoice, and *block released before goods receipt*. **These match rules
  C2 and C7: two independent methods reach the same answer.**

### 6. Automation is low exactly where volume is high

| Activity | Events | Automated |
|---|---:|---:|
| Record Goods Receipt | 313k | 27% |
| Record Invoice Receipt | 228k | **4%** |
| Clear Invoice (payment) | 194k | **0%** |
| Change Price / Quantity | 34k | 0% |

---

## Recommendations and estimated impact

![Impact](reports/figures/fig5_impact_fte.png)

| # | Recommendation | Evidence | Estimated annual impact | Confidence |
|---|---|---|---|---|
| 1 | **Automate invoice posting** (OCR / e-invoicing / evaluated receipt settlement) for high-volume vendors | 96% manual; 9.7-day posting lag | **5.7 FTE** (50% automation) | Medium |
| 2 | **Fix invoice posting in Trading & Sales first**: shared AP queue, SLA, root-cause review with both teams | 22 d / 16 d vs. 5 d best practice internally | Faster posting, fewer blocks and late payments | Medium |
| 3 | **Reduce payment blocks**: post goods receipts on time, auto-release blocks when GR arrives | 24% of items, €225M blocked | **1.3 FTE** (−30% blocks) | Medium |
| 4 | **Lock prices after invoice receipt** or require approval for changes; maintain contract prices | €79.6M changed after invoice; 34k manual changes | **1.4 FTE** + review of the €79.6M (illustrative €0.8M recovery at 1%) | Low (EUR) |
| 5 | **Enforce "no PO, no pay"** with exceptions tracked, especially in the 2-way-match flow | €41.2M after-the-fact; 58% of 2-way items | Illustrative **€2.1M** price leakage avoided (5%) | Low |
| 6 | **Reduce created-then-deleted POs** | 8,875 deletions | **0.5 FTE** | Medium |

**Total capacity: about 8.9 FTE per year (~14,200 hours).** This is capacity that can
move to supplier analysis and exception handling, not a headcount target. The EUR
levers are illustrative until validated on a sample with the business. All assumptions
live in [`analysis/06_impact.sql`](analysis/06_impact.sql) as a parameter table.

---

## Data preparation and quality decisions

| Issue | Decision | Effect |
|---|---|---|
| Dates typed by vendors (e.g. 1948, 2020) | Exclude **whole cases** with events outside 2017-01-01 – extraction date | 88 items (0.03%) |
| Three activities carry only a date (vendor invoice, debit memo, requisition) | Normalize to start of day; flag `is_date_only` | Same-day ordering becomes ambiguous (see limitations) |
| Same-minute duplicates | Kept: 90% are partial goods receipts and service entry sheets | Collapsed only for variant analysis |
| Timestamp ties within a case | `sort_order` from a validated activity catalog | Equivalent to a sorting column in a process mining data model |
| `User` = `org_resource` | One column kept; users classified as batch / human / not recorded | Enables the automation KPI |

**A data-quality check that changed a finding.** A naive count showed **14,964**
after-the-fact POs. Because the vendor invoice date has no time component, same-day
cases are ambiguous. The defensible number is **2,669 items** in this flow
(3,619 across all flows), invoiced a median of 15 days before the PO existed. The naive
count overstated the problem 5.6x.

---

## Methodology notes

- **Cases are filtered, never single events.** Removing one event from a case
  creates artificial variants.
- **Conformance runs on closed cases.** Open cases have not finished, and token replay
  penalizes them as non-conformant (right-censoring).
- **Fitness vs. precision.** Reference model v2 allows partial deliveries and
  recurring invoice cycles (fitness ↑), while keeping "goods receipt before payment"
  mandatory. Precision stayed at 0.998.
- **The model is sanity-checked.** A first refined model had duplicate activity
  labels, which token replay cannot disambiguate, and fitness dropped to 0%. The script
  now asserts that the model has no duplicate labels and that the happy path fits
  before replaying 220k traces.
- **Two edge times, two meanings.** Edge durations in a directly-follows graph cover
  only immediate successions. Business KPIs use milestones (first occurrence → first
  occurrence).

---

## Mapping to Celonis

| This project | Celonis |
|---|---|
| `activity_table` / `case_table` | Activity table / case table of a case-centric data model |
| dbt models over ERP-style tables | Data Pool → data jobs / transformations over extracted tables |
| `sort_order` | Activity sorting column |
| Milestone KPIs in SQL (`MIN(...) FILTER`) | PQL: `CALC_THROUGHPUT`, `PU_FIRST`, `FIRST_OCCURRENCE` |
| Directly-follows graph | Process Explorer |
| Variant analysis | Variant Explorer |
| Rule-based `conformance_violations` | Compliance KPIs / `MATCH_PROCESS` filters |
| Token replay vs. reference model | Conformance Checker (target BPMN, conformance rate, allowlisting) |
| `06_impact.sql` parameter table | Value framework / value calculators |

More detail in [`docs/celonis_mapping.md`](docs/celonis_mapping.md).

---

## Limitations

- **Same-day ordering** of date-only vendor invoices is ambiguous; the variant
  *vendor invoice → PO* is inflated (findings use the strict measure).
- **No payment terms or due dates**, so late payments and missed early-payment
  discounts cannot be measured.
- **Values use the cumulative net worth at PO creation.** There are no line-level
  goods receipt or invoice amounts, so value-based 3-way matching is out of scope.
- **Case notion = PO item.** Invoices that cover several items (convergence) are
  counted per item. An object-centric model (OCEL / OCPM) would represent this natively.

---

## Repository structure

```
p2p-process-mining/
├── ingest/xes_to_parquet.py        # XES → Parquet (one-off)
├── dbt_p2p/
│   ├── seeds/activity_catalog.csv  # activity dictionary: codes, ERP table, order, flags
│   ├── models/staging/             # cleaning and data-quality decisions
│   ├── models/erp/                 # ERP-style source tables
│   ├── models/marts/               # activity_table, case_table, conformance_violations
│   └── tests/                      # reconciliation test
├── analysis/                       # SQL: profiling, performance, conformance, impact
├── src/p2pm/                       # pm4py: discovery, variants, conformance, charts
├── reports/figures/                # figures used in this README
└── docs/                           # findings log, Celonis mapping
```

## How to reproduce

```bash
# 1. Environment (Ubuntu / WSL)
sudo apt install -y python3-venv graphviz
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

# 2. Data: download BPI_Challenge_2019.xes (link below) into data/
python ingest/xes_to_parquet.py data/BPI_Challenge_2019.xes data/bpi2019.parquet

# 3. Event log + rule-based conformance
cd dbt_p2p && dbt seed && dbt build && cd ..

# 4. Analysis
export PYTHONPATH=src
python -m p2pm.discovery
python -m p2pm.variants
python -m p2pm.conformance
python -m p2pm.conformance_taxonomy
for f in analysis/0*.sql; do duckdb < "$f"; done
python -m p2pm.charts
```

---

## Data source

van Dongen, B.F. (2019). *BPI Challenge 2019.* 4TU.ResearchData.
https://doi.org/10.4121/uuid:d06aff4b-79f0-45e6-8ec8-e19730c248f1
(download: https://figshare.com/articles/dataset/BPI_Challenge_2019/12715853).
See the dataset page for its license terms. pm4py is used under the AGPL-3.0 license.

**Author:** Felix · [github.com/fsfbolivar](https://github.com/fsfbolivar)
