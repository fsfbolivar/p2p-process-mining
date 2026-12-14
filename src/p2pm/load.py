import duckdb
import pandas as pd
import pm4py

DB = "warehouse.duckdb"


def _to_object_strings(df: pd.DataFrame) -> pd.DataFrame:
    """pm4py espera strings como object; DuckDB y pandas modernos los entregan respaldados por Arrow."""
    for c in df.columns:
        s = df[c]
        if not (pd.api.types.is_numeric_dtype(s)
                or pd.api.types.is_bool_dtype(s)
                or pd.api.types.is_datetime64_any_dtype(s)):
            df[c] = s.astype(object)
    return df


def load_log(item_category: str | None = None):
    query = """
        SELECT a.case_key, a.activity, a.event_time, a.sort_order,
               a.user_type, a.is_rework, a.amount_eur,
               c.item_category, c.vendor_id, c.spend_area, c.net_value_eur
        FROM activity_table a
        JOIN case_table c USING (case_key)
    """
    params = []
    if item_category:
        query += " WHERE c.item_category = ?"
        params = [item_category]
    query += " ORDER BY a.case_key, a.sort_order"

    with duckdb.connect(DB, read_only=True) as con:
        df = con.execute(query, params).df()

    df = _to_object_strings(df)
    log = pm4py.format_dataframe(
        df, case_id="case_key", activity_key="activity", timestamp_key="event_time"
    )
    return _to_object_strings(log)   # format_dataframe vuelve a castear el case id
