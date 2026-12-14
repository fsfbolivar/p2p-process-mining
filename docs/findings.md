# Findings log — Category: 3-way match, invoice before GR (220,946 items, 88% of volume)

## Data preparation
- 88 cases (0.03%) excluded: events outside 2017-01-01 – extraction date (vendor-typed document dates, e.g. 1948, 2020).
- 3 activities are date-only (vendor invoice, debit memo, requisition) → normalized to start of day.
- Duplicate same-minute events kept: 90% are partial goods receipts / service entry sheets.

## Discovery & variants
- 7,492 variants; 36 cover 80% of cases (5,708 / 32 after collapsing consecutive repeats).
- Happy path (PO → Vendor invoice → GR → Invoice receipt → Clear) = 25.7% of cases.
- Inductive Miner places Goods Receipt in parallel with the invoice branch: matches the category's business rule.

## Compliance signals
- After-the-fact POs: 2,669 items (1.2%), €4.0M, vendor invoice dated a median of 15 days before PO creation.
  (Naive count incl. same-day = 14,964 → overstated 5.6x due to date-only granularity.)
- PO created and deleted: 4,807 items (2.2%).

## Performance (median)
- AP posting lag (vendor invoice → invoice receipt): 4 days
- GR → invoice receipt: 9 days
- Invoice receipt → clearing: ~1 month (likely payment terms, to be validated)
