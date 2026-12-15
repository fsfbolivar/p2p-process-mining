import duckdb
import pandas as pd
from p2pm.load import load_log, _to_object_strings

CAT = "3-way match, invoice before GR"
CASE, ACT = "case:concept:name", "concept:name"
MODEL_ACTS = {
    "Create Purchase Requisition Item", "Create Purchase Order Item",
    "Receive Order Confirmation", "Record Goods Receipt", "Vendor creates invoice",
    "Record Invoice Receipt", "Remove Payment Block", "Clear Invoice",
}

diag = pd.read_csv("reports/conformance_tbr.csv", dtype={"case_id": object})

with duckdb.connect("warehouse.duckdb", read_only=True) as con:
    flags = con.execute("""
        SELECT case_key AS case_id, has_clearing, is_deleted
        FROM case_table WHERE item_category = ?""", [CAT]).df()
    c5 = con.execute("""
        SELECT DISTINCT case_key FROM conformance_violations
        WHERE rule_id = 'C5'""").df()

flags = _to_object_strings(flags)
c5_strict = set(c5["case_key"].astype(object))
diag = diag.merge(flags, on="case_id", how="left")

log = load_log(CAT)
projected = log[log[ACT].isin(MODEL_ACTS)]

# --- CAMBIO v2 ---------------------------------------------------------------
# Antes: solo detectaba casos cuya PRIMERA actividad era la factura del proveedor.
# Ahora: detecta la factura antes de la PO en CUALQUIER posición
# (por ejemplo: Requisición → Factura → PO).
pos = (projected.assign(pos=projected.groupby(CASE).cumcount())
                .groupby([CASE, ACT])["pos"].min()
                .unstack())
vi_before_po = set(
    pos.index[pos["Vendor creates invoice"] < pos["Create Purchase Order Item"]]
)
# -----------------------------------------------------------------------------


def classify(r):
    if r.is_fit:
        return "0. Conformant"
    if r.is_deleted:
        return "1. Deleted PO item"
    if not r.has_clearing:
        return "2. Open at extraction (not yet paid)"
    if r.case_id in c5_strict:
        return "3. After-the-fact PO (invoice dated before PO)"
    if r.case_id in vi_before_po:                      # <-- antes: starts_with_vi
        return "4. Same-day invoice/PO (timestamp ambiguity)"
    return "5. Other order deviation"


diag["deviation_class"] = diag.apply(classify, axis=1)

summary = (diag.groupby("deviation_class")
               .agg(cases=("case_id", "count"), value_meur=("net_value_eur", "sum")))
summary["pct"] = (summary["cases"] / summary["cases"].sum() * 100).round(1)
summary["value_meur"] = (summary["value_meur"] / 1e6).round(1)
print(summary.to_string())

# Tasa de conformance real: solo casos cerrados y no borrados
closed = diag[diag["has_clearing"] & ~diag["is_deleted"]]
true_rate = closed["is_fit"].mean()
adj_rate = closed["deviation_class"].isin(
    ["0. Conformant", "4. Same-day invoice/PO (timestamp ambiguity)"]).mean()
print(f"\nClosed, non-deleted cases: {len(closed):,}")
print(f"Conformance rate (strict):                   {true_rate:.1%}")
print(f"Conformance rate (excl. same-day ambiguity): {adj_rate:.1%}")

# ¿Qué son las "otras" desviaciones?
other_ids = set(diag.loc[diag["deviation_class"] == "5. Other order deviation", "case_id"])
print("\nTop 'other' deviation variants:")
print(projected[projected[CASE].isin(other_ids)]
      .groupby(CASE)[ACT].agg(" → ".join)
      .value_counts().head(6).to_string())

diag.to_csv("reports/conformance_classified.csv", index=False)
