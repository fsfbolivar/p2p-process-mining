import pm4py
from p2pm.load import load_log

CAT = "3-way match, invoice before GR"
OUT = "reports"
CASE, ACT = "case:concept:name", "concept:name"

log = load_log(CAT)
n_cases = log[CASE].nunique()


def variant_table(df, label):
    v = (df.groupby(CASE, sort=False)[ACT]
           .agg(" → ".join).value_counts()
           .rename_axis("variant").reset_index(name="cases"))
    v["pct"] = v["cases"] / n_cases
    v["cum_pct"] = v["pct"].cumsum()
    v["n_steps"] = v["variant"].str.count("→") + 1
    k80 = (v["cum_pct"] < 0.80).sum() + 1
    print(f"\n[{label}] variants={len(v):,} | top-1={v.pct.iloc[0]:.1%} "
          f"| top-10={v.cum_pct.iloc[min(9, len(v)-1)]:.1%} | variants for 80% of cases={k80:,}")
    print(v.head(10)[["cases", "pct", "cum_pct", "variant"]].to_string(index=False))
    v.to_csv(f"{OUT}/variants_{label}.csv", index=False)
    return v


# 1) Variantes tal cual
raw = variant_table(log, "raw")

# 2) Variantes colapsando repeticiones consecutivas (GR→GR→GR = GR)
prev = log.groupby(CASE)[ACT].shift()
keep = (log[ACT] != prev).fillna(True)      # el primer evento de cada caso siempre se queda
collapsed_log = log[keep.astype(bool)]
collapsed = variant_table(collapsed_log, "collapsed")

# 3) Inductive Miner sobre las 20 variantes principales (colapsadas)
top = pm4py.filter_variants_top_k(collapsed_log, 20)
print(f"\nTop-20 collapsed variants cover {top[CASE].nunique() / n_cases:.1%} of cases")

tree = pm4py.discover_process_tree_inductive(top, noise_threshold=0.2)
print(tree)
bpmn = pm4py.discover_bpmn_inductive(top, noise_threshold=0.2)
pm4py.save_vis_bpmn(bpmn, f"{OUT}/figures/bpmn_inductive_top20.svg")
pm4py.save_vis_process_tree(tree, f"{OUT}/figures/process_tree_top20.svg")
