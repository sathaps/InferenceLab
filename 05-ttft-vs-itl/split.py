"""Split each run's per-request records into chat requests and long requests.

For each kind: median and p99 time to first token, and the gaps between consecutive tokens pooled
over all requests of that kind (p50, p99, p99.9 and the longest gap), which shows the stalls that a
per-request average hides. Warm-up requests are left out.
Usage: python3 split.py RESULTS_DIR > by_kind.csv
"""
import json, sys
from pathlib import Path
import numpy as np, pandas as pd

LONG_FROM = 4000   # input tokens; the mix uses 1,000 and 30,000

rows = []
for run in sorted(Path(sys.argv[1] if len(sys.argv) > 1 else "results").glob("*/profile_export.jsonl")):
    meta = json.loads((run.parent / "meta.json").read_text())
    kinds = {}
    for line in run.open():
        r = json.loads(line)
        if r["metadata"].get("benchmark_phase") != "profiling":
            continue
        m = r["metrics"]
        if "time_to_first_token" not in m:
            continue
        kind = "long" if m["input_sequence_length"]["value"] >= LONG_FROM else "chat"
        k = kinds.setdefault(kind, {"ttft": [], "gaps": []})
        k["ttft"].append(m["time_to_first_token"]["value"])
        k["gaps"].extend(m.get("inter_chunk_latency", {}).get("value", [])[1:])
    for kind, k in kinds.items():
        t, g = np.array(k["ttft"]), np.array(k["gaps"] or [np.nan])
        rows.append({**meta, "kind": kind, "requests": len(t),
                     "ttft_p50_ms": np.percentile(t, 50), "ttft_p99_ms": np.percentile(t, 99),
                     "gap_p50_ms": np.nanpercentile(g, 50), "gap_p99_ms": np.nanpercentile(g, 99),
                     "gap_p999_ms": np.nanpercentile(g, 99.9), "gap_max_ms": np.nanmax(g)})
print(pd.DataFrame(rows).to_csv(index=False, float_format="%.4g"), end="")
