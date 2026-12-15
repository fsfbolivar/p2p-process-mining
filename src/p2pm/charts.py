"""Static figures for the README (PNG, light background).

Run from the repo root:  python -m p2pm.charts
"""
import duckdb
import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd

DB = "warehouse.duckdb"
OUT = "reports/figures"
CAT = "3-way match, invoice before GR"

# Palette (reference instance, light mode)
ACCENT = "#257de0"      # categorical slot 1: the bars the story is about
MUTED = "#c9c9c9"       # context bars
TEXT = "#191919"
TEXT_2 = "#666666"
GRID = "#e6e6e6"

plt.rcParams.update({
    "font.size": 10,
    "axes.edgecolor": GRID,
    "axes.labelcolor": TEXT_2,
    "xtick.color": TEXT_2,
    "ytick.color": TEXT,
    "axes.spines.top": False,
    "axes.spines.right": False,
    "axes.spines.left": False,
    "figure.facecolor": "white",
    "axes.facecolor": "white",
})


def _finish(fig, ax, title, subtitle, path, source="Source: BPI Challenge 2019, own analysis"):
    # Title and subtitle anchored to the FIGURE's left edge (not the axes), so long
    # y-axis labels can't push them off the right side. Header height is fixed in inches.
    h = fig.get_figheight()
    fig.text(0.01, 1 - 0.12 / h, title, fontsize=13, color=TEXT, fontweight="bold", va="top")
    fig.text(0.01, 1 - 0.42 / h, subtitle, fontsize=10, color=TEXT_2, va="top")
    fig.text(0.01, 0.01, source, fontsize=8, color=TEXT_2)
    fig.tight_layout(rect=(0, 0.03, 1, 1 - 0.75 / h))
    fig.savefig(path, dpi=150)
    plt.close(fig)
    print(f"saved {path}")


def hbar(df, label_col, value_col, highlight, title, subtitle, xlabel, path, fmt="{:.0f}"):
    """Horizontal bar chart, sorted, highlighted bars in the accent color."""
    df = df.sort_values(value_col)
    colors = [ACCENT if lbl in highlight else MUTED for lbl in df[label_col]]
    fig, ax = plt.subplots(figsize=(8, 0.42 * len(df) + 1.6))
    bars = ax.barh(df[label_col], df[value_col], color=colors, height=0.6,
                   edgecolor="white", linewidth=2)
    for bar, v in zip(bars, df[value_col]):
        ax.text(bar.get_width(), bar.get_y() + bar.get_height() / 2, "  " + fmt.format(v),
                va="center", fontsize=9, color=TEXT)
    ax.xaxis.grid(True, color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    ax.tick_params(axis="y", length=0)
    ax.set_xlabel(xlabel)
    ax.set_xlim(0, df[value_col].max() * 1.15)
    _finish(fig, ax, title, subtitle, path)


def chart_variant_pareto(variants: pd.DataFrame, path: str):
    v = variants.reset_index(drop=True)
    v["rank"] = v.index + 1
    k80 = int((v["cum_pct"] < 0.80).sum() + 1)
    top = v[v["rank"] <= 200]

    fig, ax = plt.subplots(figsize=(8, 4.4))
    ax.plot(top["rank"], top["cum_pct"] * 100, color=ACCENT, linewidth=2)
    ax.axhline(80, color=TEXT_2, linewidth=0.8, linestyle=(0, (3, 3)))
    ax.scatter([1, k80], [v.loc[0, "cum_pct"] * 100, v.loc[k80 - 1, "cum_pct"] * 100],
               s=50, color=ACCENT, edgecolor="white", linewidth=2, zorder=3)
    ax.annotate(f"Happy path alone: {v.loc[0, 'pct']:.1%} of items",
                (1, v.loc[0, "cum_pct"] * 100), xytext=(12, -4),
                textcoords="offset points", fontsize=9, color=TEXT, va="top")
    ax.annotate(f"{k80} variants cover 80% of items",
                (k80, v.loc[k80 - 1, "cum_pct"] * 100), xytext=(10, -14),
                textcoords="offset points", fontsize=9, color=TEXT)
    ax.set_xlim(0, 200)
    ax.set_ylim(0, 100)
    ax.yaxis.grid(True, color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    ax.spines["left"].set_visible(False)
    ax.set_xlabel("Variants, most frequent first (top 200 shown)")
    ax.set_ylabel("Cumulative % of items")
    _finish(fig, ax, "A few variants carry most of the volume",
            f"{len(v):,} variants in total; the long tail is mostly rework and exceptions", path)


def main():
    with duckdb.connect(DB, read_only=True) as con:
        segments = con.execute(f"""
            WITH m AS (
                SELECT case_key,
                       MIN(event_time) FILTER (WHERE activity = 'Create Purchase Order Item') AS po_at,
                       MIN(event_time) FILTER (WHERE activity = 'Vendor creates invoice')     AS vi_at,
                       MIN(event_time) FILTER (WHERE activity = 'Record Goods Receipt')       AS gr_at,
                       MIN(event_time) FILTER (WHERE activity = 'Record Invoice Receipt')     AS ir_at,
                       MAX(event_time) FILTER (WHERE activity = 'Clear Invoice')              AS clear_at
                FROM activity_table GROUP BY 1
            ),
            seg AS (
                SELECT case_key, 'PO → goods receipt' AS segment, date_diff('hour', po_at, gr_at) / 24.0 AS d FROM m
                UNION ALL SELECT case_key, 'Vendor invoice → invoice posted', date_diff('hour', vi_at, ir_at) / 24.0 FROM m
                UNION ALL SELECT case_key, 'Goods receipt → invoice posted',  date_diff('hour', gr_at, ir_at) / 24.0 FROM m
                UNION ALL SELECT case_key, 'Invoice posted → payment',        date_diff('hour', ir_at, clear_at) / 24.0 FROM m
            )
            SELECT segment, MEDIAN(d) AS median_days
            FROM seg JOIN case_table c USING (case_key)
            WHERE c.item_category = '{CAT}' AND d >= 0
            GROUP BY 1
        """).df()

        ap_lag = con.execute(f"""
            WITH m AS (
                SELECT case_key,
                       MIN(event_time) FILTER (WHERE activity = 'Vendor creates invoice') AS vi_at,
                       MIN(event_time) FILTER (WHERE activity = 'Record Invoice Receipt') AS ir_at
                FROM activity_table GROUP BY 1
            )
            SELECT c.spend_area, MEDIAN(date_diff('day', m.vi_at, m.ir_at)) AS median_days
            FROM m JOIN case_table c USING (case_key)
            WHERE c.item_category = '{CAT}' AND m.ir_at >= m.vi_at
            GROUP BY 1 HAVING COUNT(*) > 2000
        """).df()

    # The impact model lives in one place: run the SQL file, take its final SELECT
    impact = duckdb.connect().execute(open("analysis/06_impact.sql").read()).df()

    variants = pd.read_csv("reports/variants_raw.csv")
    conf = pd.read_csv("reports/conformance_classified.csv")

    # 1) Variant Pareto
    chart_variant_pareto(variants, f"{OUT}/fig1_variant_pareto.png")

    # 2) Where the time goes
    hbar(segments, "segment", "median_days", {"Invoice posted → payment"},
         "Where the time goes between PO and payment",
         "Median days per segment, 3-way match / invoice before GR (220,946 items)",
         "Median days", f"{OUT}/fig2_time_by_segment.png", fmt="{:.1f} d")

    # 3) AP posting lag by spend area
    ap_lag["spend_area"] = ap_lag["spend_area"].replace("", "(blank)")
    hbar(ap_lag, "spend_area", "median_days", {"Trading & End Products", "Sales"},
         "Invoice posting lag depends on who buys",
         "Median days from vendor invoice date to posting, by spend area (>2,000 items)",
         "Median days", f"{OUT}/fig3_ap_lag_by_spend_area.png", fmt="{:.0f} d")

    # 4) Conformance: what the non-fitting cases really are
    tax = conf.groupby("deviation_class").size().rename("cases").reset_index()
    tax["pct"] = tax["cases"] / tax["cases"].sum() * 100
    tax["deviation_class"] = tax["deviation_class"].str.replace(r"^\d\.\s*", "", regex=True)
    real = tax.loc[tax["deviation_class"] == "Other order deviation", "pct"].iloc[0]
    hbar(tax, "deviation_class", "pct", {"Other order deviation"},
         f"Only {real:.1f}% of items are real order deviations",
         "Share of items by conformance class vs. reference model v2 (token replay)",
         "% of items", f"{OUT}/fig4_conformance_taxonomy.png", fmt="{:.1f}%")

    # 5) Capacity impact by lever
    cap = impact[impact["type"] == "capacity"].copy()
    cap["lever"] = cap["lever"].str.replace(r"^\d\.\s*", "", regex=True)
    hbar(cap, "lever", "fte", {"Automate invoice posting"},
         "Invoice automation is the largest capacity lever",
         "Estimated FTE released per year (assumptions in analysis/06_impact.sql)",
         "FTE per year", f"{OUT}/fig5_impact_fte.png", fmt="{:.1f} FTE")


if __name__ == "__main__":
    main()
