"""Dollars per million tokens on the rented GPU at each measured load level.

cost per million output tokens = hourly price / (output tokens per second * 3600) * 1,000,000
The blended figure divides by input plus output tokens, the way API prices are often compared.
Usage: GPU_PRICE=2.49 python3 cost.py      (price in dollars per GPU hour; default 2.49)
"""
import os
import pandas as pd

price = float(os.environ.get("GPU_PRICE", "2.49"))
df = pd.read_csv("summary.csv")
df = df[df["where"] == "self_hosted"].sort_values("concurrency")
out = pd.DataFrame({
    "concurrency": df["concurrency"],
    "output_tok_per_s": df["output_tok_per_s"],
    "ttft_p50_ms": df["ttft_p50_ms"], "ttft_p99_ms": df["ttft_p99_ms"], "itl_p50_ms": df["itl_p50_ms"],
    "usd_per_m_output": price / (df["output_tok_per_s"] * 3600) * 1e6,
    "usd_per_m_all_tokens": price / ((df["output_tok_per_s"] + df["prompt_tok_per_s"]) * 3600) * 1e6,
    "gpu_usd_per_hour": price,
})
out.to_csv("cost.csv", index=False, float_format="%.4g")
print(out.to_string(index=False, float_format=lambda v: f"{v:.3g}"))
