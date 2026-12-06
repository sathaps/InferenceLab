"""Turn a results folder into one CSV row per benchmark run, printed to stdout.

Each run folder holds meta.json (the settings, written by run.sh), AIPerf's profile_export_aiperf.json
and two snapshots of the server's /metrics. Latencies are in ms, throughputs in tokens or requests
per second. Server counters are reported as the increase during the run.
Usage: python3 collect.py RESULTS_DIR > summary.csv
"""
import json, re, sys
from pathlib import Path
import pandas as pd

STATS = {
    "time_to_first_token": ("ttft", ["p50", "p90", "p99"]),
    "inter_token_latency": ("itl", ["p50", "p90", "p99"]),
    "request_latency": ("e2e", ["p50", "p99"]),
}
COUNTERS = ["vllm:num_preemptions_total", "vllm:prompt_tokens_total", "vllm:generation_tokens_total",
            "vllm:prefix_cache_queries_total", "vllm:prefix_cache_hits_total", "vllm:request_success_total"]


def counters(path):
    out = {}
    if not path.exists():
        return out
    for line in path.read_text().splitlines():
        m = re.match(r"^([a-z_:]+)(\{[^}]*\})?\s+([0-9.eE+-]+)$", line)
        if m and m[1] in COUNTERS:
            out[m[1]] = out.get(m[1], 0.0) + float(m[3])
    return out


def row(run):
    d = json.loads((run / "profile_export_aiperf.json").read_text())
    r = {"run": run.name}
    meta = run / "meta.json"
    if meta.exists():
        r.update(json.loads(meta.read_text()))
    for key, (short, stats) in STATS.items():
        for s in stats:
            r[f"{short}_{s}_ms"] = (d.get(key) or {}).get(s)
    r["requests"] = (d.get("request_count") or {}).get("avg")
    r["req_per_s"] = (d.get("request_throughput") or {}).get("avg")
    r["output_tok_per_s"] = (d.get("output_token_throughput") or {}).get("avg")
    dur = (d.get("benchmark_duration") or {}).get("avg")
    pt = (d.get("total_usage_prompt_tokens") or d.get("total_isl") or {}).get("avg")
    r["prompt_tok_per_s"] = pt / dur if pt and dur else None
    r["errors"] = sum(e.get("count", 0) for e in (d.get("error_summary") or []))
    before, after = counters(run / "server_metrics_before.txt"), counters(run / "server_metrics_after.txt")
    for c in COUNTERS:
        if c in after:
            r[c.split(":")[1].replace("_total", "")] = after[c] - before.get(c, 0.0)
    return r


def main():
    root = Path(sys.argv[1] if len(sys.argv) > 1 else "results")
    rows = [row(p.parent) for p in sorted(root.glob("*/profile_export_aiperf.json"))]
    df = pd.DataFrame(rows)
    print(df.to_csv(index=False, float_format="%.4g"), end="")


if __name__ == "__main__":
    main()
