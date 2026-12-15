import pandas as pd
import pm4py
from p2pm.load import load_log

CAT = "3-way match, invoice before GR"
OUT = "reports"
CASE, ACT = "case:concept:name", "concept:name"

# Modelo de referencia (to-be) como process tree:
#   ->  secuencia, X  elección exclusiva, +  paralelo, *( cuerpo, redo )  bucle, tau  paso silencioso
REFERENCE_MODEL = """
->(
    X( tau, 'Create Purchase Requisition Item' ),
    'Create Purchase Order Item',
    X( tau, 'Receive Order Confirmation' ),
    *(
        ->(
            +(
                *( 'Record Goods Receipt', tau ),
                ->( 'Vendor creates invoice', 'Record Invoice Receipt' )
            ),
            X( tau, 'Remove Payment Block' ),
            'Clear Invoice'
        ),
        tau
    )
)
"""

tree = pm4py.parse_process_tree(REFERENCE_MODEL)
net, im, fm = pm4py.convert_to_petri_net(tree)

# Prueba de cordura: el happy path debe encajar perfecto
labels = [t.label for t in net.transitions if t.label]
assert len(labels) == len(set(labels)), f"Duplicate labels in model: {labels}"

import pandas as pd
happy = pd.DataFrame({
    "case:concept:name": ["T1"] * 5,
    "concept:name": ["Create Purchase Order Item", "Vendor creates invoice",
                     "Record Goods Receipt", "Record Invoice Receipt", "Clear Invoice"],
    "time:timestamp": pd.date_range("2018-01-01", periods=5, freq="D"),
})
hp = pm4py.fitness_token_based_replay(happy, net, im, fm)
assert hp["perc_fit_traces"] == 100.0, f"Happy path does not fit the model: {hp}"
print("Sanity check passed: happy path fits, no duplicate labels.")

pm4py.save_vis_bpmn(pm4py.convert_to_bpmn(tree), f"{OUT}/figures/reference_model_v2_bpmn.svg")

log = load_log(CAT)
n_cases = log[CASE].nunique()
model_acts = {t.label for t in net.transitions if t.label}

# 1) Actividades fuera del modelo (retrabajo, borrados, cancelaciones...)
outside = log[~log[ACT].isin(model_acts)]
print(f"cases={n_cases:,} | cases with activities outside the model: "
      f"{outside[CASE].nunique():,} ({outside[CASE].nunique() / n_cases:.1%})")
print((outside.groupby(ACT)[CASE].nunique()
              .sort_values(ascending=False).head(8)
              .rename("cases").to_string()))

# 2) Token replay sobre el log proyectado a las actividades del modelo (mide el ORDEN)
projected = log[log[ACT].isin(model_acts)]
fitness = pm4py.fitness_token_based_replay(projected, net, im, fm)
print(f"\nperc_fit_traces={fitness['perc_fit_traces']:.1f}% | "
      f"avg_trace_fitness={fitness['average_trace_fitness']:.3f} | "
      f"log_fitness={fitness['log_fitness']:.3f}")

precision = pm4py.precision_token_based_replay(projected, net, im, fm)
print(f"precision={precision:.3f}")

# 3) Diagnóstico por caso → raíz del problema por segmento
diag = pm4py.conformance_diagnostics_token_based_replay(
    projected, net, im, fm, return_diagnostics_dataframe=True
)
attrs = log.groupby(CASE)[["spend_area", "vendor_id", "net_value_eur"]].first()
diag = diag.merge(attrs, left_on="case_id", right_index=True, how="left")

print(f"\nnon-fitting cases={(~diag['is_fit']).sum():,} | value €"
      f"{diag.loc[~diag['is_fit'], 'net_value_eur'].sum() / 1e6:.1f}M")

by_area = (diag.groupby("spend_area")
               .agg(cases=("case_id", "count"),
                    fit_rate=("is_fit", "mean"),
                    avg_fitness=("trace_fitness", "mean"))
               .query("cases > 2000")
               .sort_values("fit_rate"))
print("\nConformance by spend area (lowest first):")
print(by_area.round(3).to_string())

# 4) ¿Qué variantes no encajan? (explica el "por qué")
nonfit_ids = set(diag.loc[~diag["is_fit"], "case_id"])
nonfit_variants = (projected[projected[CASE].isin(nonfit_ids)]
                   .groupby(CASE)[ACT].agg(" → ".join)
                   .value_counts().head(5))
print("\nTop non-fitting variants:")
print(nonfit_variants.to_string())

diag.to_csv(f"{OUT}/conformance_tbr.csv", index=False)
