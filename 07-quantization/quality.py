"""Collect the GSM8K scores written by lm-evaluation-harness into one CSV.
Usage: python3 quality.py QUALITY_DIR > quality.csv
"""
import json, sys
from pathlib import Path
import pandas as pd

rows = []
for f in sorted(Path(sys.argv[1] if len(sys.argv) > 1 else "quality").rglob("results_*.json")):
    d = json.loads(f.read_text())
    g = d["results"].get("gsm8k", {})
    rows.append({"model": d.get("model_name") or f.parts[1],
                 "strict_match": g.get("exact_match,strict-match"),
                 "strict_stderr": g.get("exact_match_stderr,strict-match"),
                 "flexible_match": g.get("exact_match,flexible-extract"),
                 "flexible_stderr": g.get("exact_match_stderr,flexible-extract"),
                 "questions": (d.get("n-samples") or {}).get("gsm8k", {}).get("effective")})
print(pd.DataFrame(rows).to_csv(index=False, float_format="%.4f"), end="")
