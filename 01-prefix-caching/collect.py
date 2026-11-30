"""Pull time to first token and throughput out of the AIPerf exports into one CSV."""
import json, re
from pathlib import Path
import pandas as pd

rows = []
for exp in Path("results").glob("*/**/profile_export_aiperf.json"):
    tag = exp.relative_to("results").parts[0]          # e.g. on_shared_4000_c8
    m = re.match(r"(on|off)_(shared|unique)_(\d+)_c(\d+)", tag)
    if not m:
        continue
    d = json.loads(exp.read_text())
    ttft = d.get("time_to_first_token", {})
    rows.append({
        "cache": m[1], "prefix": m[2], "prefix_tokens": int(m[3]), "concurrency": int(m[4]),
        "ttft_p50_ms": ttft.get("p50"), "ttft_p99_ms": ttft.get("p99"),
        "req_per_s": d.get("request_throughput", {}).get("avg"),
    })

df = pd.DataFrame(rows).sort_values(["prefix", "concurrency", "prefix_tokens", "cache"])
df.to_csv("summary.csv", index=False)
print(df.to_string(index=False))
