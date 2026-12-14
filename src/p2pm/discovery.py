import pm4py
from p2pm.load import load_log

CAT = "3-way match, invoice before GR"
OUT = "reports/figures"


def filter_dfg(dfg, start, end, min_share=0.01):
    """Deja las flechas con >= min_share de las transiciones y mantiene start/end consistentes."""
    total = sum(dfg.values())
    dfg_f = {edge: n for edge, n in dfg.items() if n / total >= min_share}
    nodes = {a for edge in dfg_f for a in edge}
    start_f = {a: n for a, n in start.items() if a in nodes}
    end_f = {a: n for a, n in end.items() if a in nodes}
    return dfg_f, start_f, end_f


log = load_log(CAT)
print(f"cases={log['case:concept:name'].nunique():,} events={len(log):,} "
      f"activities={log['concept:name'].nunique()}")

# 1) DFG completo: el "espagueti"
dfg, start, end = pm4py.discover_dfg(log)
pm4py.save_vis_dfg(dfg, start, end, f"{OUT}/dfg_01_full_spaghetti.svg")

# 2) DFG filtrado por frecuencia
dfg_f, start_f, end_f = filter_dfg(dfg, start, end, min_share=0.01)
pm4py.save_vis_dfg(dfg_f, start_f, end_f, f"{OUT}/dfg_02_frequency_filtered.svg")

# 3) DFG de rendimiento sobre las mismas flechas
perf, _, _ = pm4py.discover_performance_dfg(log)
perf_f = {edge: v for edge, v in perf.items() if edge in dfg_f}
pm4py.save_vis_performance_dfg(perf_f, start_f, end_f,
                               f"{OUT}/dfg_03_performance_median.svg",
                               aggregation_measure="median")

kept = sum(dfg_f.values()) / sum(dfg.values())
print(f"edges full={len(dfg)} filtered={len(dfg_f)} "
      f"| filtered keeps {kept:.1%} of transitions")
