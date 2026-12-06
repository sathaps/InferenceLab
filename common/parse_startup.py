"""Read memory and startup figures from vLLM's startup logs (LOG_DIR/*_server.log) into a CSV.

The patterns follow vLLM's log wording; a figure that a given vLLM version does not print is left
empty instead of guessed.
Usage: python3 parse_startup.py LOG_DIR > memory.csv
"""
import re, sys
from pathlib import Path
import pandas as pd

PATTERNS = {
    "weights_gib": r"Model loading took ([\d.]+) ?GiB",
    "load_s": r"Model loading took [\d.]+ ?GiB (?:memory )?and ([\d.]+) seconds",
    "weights_load_s": r"Loading weights took ([\d.]+) seconds",
    "kv_cache_tokens": r"GPU KV cache size: ([\d,]+) tokens",
    "kv_cache_gib": r"Available KV cache memory: ([\d.]+) ?GiB",
    "max_concurrency_x": r"Maximum concurrency for [\d,]+ tokens per request: ([\d.]+)x",
    "compile_s": r"torch\.compile (?:takes|took) ([\d.]+) ?s in total",
    "graph_capture_s": r"Graph capturing finished in ([\d.]+) secs?",
    "startup_s": r"init engine \(profile, create kv cache, warmup model\) took ([\d.]+) seconds",
    "vllm_version": r"vLLM API server version ([\w.+-]+)",
}

rows = []
for log in sorted(Path(sys.argv[1] if len(sys.argv) > 1 else "logs").glob("*_server.log")):
    text = log.read_text(errors="replace")
    r = {"server": log.name.replace("_server.log", "")}
    for k, p in PATTERNS.items():
        m = re.search(p, text)
        r[k] = m[1].replace(",", "") if m else None
    rows.append(r)
print(pd.DataFrame(rows).to_csv(index=False), end="")
