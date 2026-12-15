# Findings log — BPI Challenge 2019 (Purchase-to-Pay)

Scope: 251,646 PO items after data preparation. Deep-dive category:
**3-way match, invoice before GR** (220,946 items, 88% of volume).

## Data preparation
- 88 cases (0.03%) excluded: events outside 2017-01-01 – extraction date (vendor-typed document dates, e.g. 1948, 2020).
- 3 activities are date-only (vendor invoice, debit memo, requisition) → normalized to start of day.
- Duplicate same-minute events kept: 90% are partial goods receipts / service entry sheets.
- Event log rebuilt from ERP-style tables (EKPO, MSEG, RBKP, BSAK, CDPOS analogues) with a reconciliation test.

## Discovery & variants
- 7,492 variants; 36 cover 80% of cases (5,708 / 32 after collapsing consecutive repeats).
- Happy path (PO → Vendor invoice → GR → Invoice receipt → Clear) = 25.7% of items.
- Inductive Miner places Goods Receipt in parallel with the invoice branch, matching the category's business rule.

## Performance (closed items, medians)
- End-to-end PO → payment: 77 days (p90: 128).
- PO → goods receipt: 9.8 days.
- AP posting lag (vendor invoice → invoice receipt): 9.7 days (p90: 43.7).
  - By spend area: Trading & End Products 22 d, Sales 16 d vs. Packaging / CAPEX 5 d.
- Payment blocks: 24.3% of items, €224.6M, median 6.1 days blocked (p90: 58).
- Payment timing: no clustering at net-30/60; 29% cleared >65 days after posting.
  Requires vendor payment terms to separate late payment from long terms.
- Automation: invoice posting 4.1%, clearing 0%, price/quantity changes 0% batch.

## Conformance (rule-based)
- Hard 3-way-match controls hold:
  - C1 invoice before GR under GR-based IV: 0 violations.
  - C2 paid before GR: 655 items (0.3%). C3 paid without invoice: 408. C7 block released before GR: 557.
  - Items violating any high-severity rule: 0.4%.
- Soft-control issues carry the value:
  - C4 price changed after invoice receipt: 2,370 items, €79.6M (invoice-after-GR: 1.6% of items, €59.3M).
  - C5 after-the-fact PO: 3,619 items, €41.2M; 58% of 2-way-match items.
  - Naive after-the-fact count incl. same-day = 14,964 → overstated 5.6x due to date-only granularity.
- PO created and deleted: 4,807 items (2.2%).

### Model-based conformance (token replay, pm4py)
- Reference model v2: optional requisition/confirmation → PO → repeatable cycle of
  [ goods receipt(s) ∥ vendor invoice → invoice receipt ] → optional block release → clearing.
- Raw: 68.0% of traces fit, but 18% are open at extraction and 4% deleted POs (right-censoring).
- **Closed, non-deleted items: 86.5% conformant (93.1% excluding same-day timestamp ambiguity).** Precision 0.998.
- Residual deviations: 4.2% of items (€59M). Real deviations (PO → payment without GR/invoice;
  block released before GR) match rule-based checks C2 and C7: two independent methods, same answer.
- Trading & End Products: lowest conformance (53% raw fit) and slowest AP posting (22 d).
- Pitfall caught: duplicate activity labels broke token replay (0% fitness); a happy-path sanity check now guards the model.

## Known limitations
- Same-day ordering of date-only vendor invoices is ambiguous (variant "Vendor invoice → PO" inflated).
- No payment terms / due dates → late payment and discount capture not measurable.
- Values use cumulative net worth at PO creation; no line-level GR/invoice amounts for value matching.

## Impact (annual, assumptions in analysis/06_impact.sql)
- Capacity: ≈ 8.9 FTE / ~14,200 h per year
  - Invoice posting automation (96% manual today): 5.7 FTE
  - PO price/quantity change reduction: 1.4 FTE | Payment block reduction: 1.3 FTE | Deleted POs: 0.5 FTE
- Value (illustrative, low confidence): €2.1M off-contract price leakage on after-the-fact spend;
  €0.8M recovery from post-invoice price changes (€79.6M base).
