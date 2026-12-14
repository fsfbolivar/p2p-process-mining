# ingest/xes_to_parquet.py
import sys
import pm4py

src, dst = sys.argv[1], sys.argv[2]
df = pm4py.read_xes(src)          # devuelve un pandas DataFrame
df.columns = [c.replace(":", "_").replace(" ", "_").replace(".", "") for c in df.columns]
df.to_parquet(dst, index=False)
print(df.shape)
print(df.dtypes)
