"""Chart for the post: median time to first token versus shared prefix length, cache off and on."""
import pandas as pd
import matplotlib.pyplot as plt

df = pd.read_csv("summary.csv")
df = df[df.prefix == "shared"]
fig, axes = plt.subplots(1, 2, figsize=(10, 4), sharey=False)
for ax, c in zip(axes, sorted(df.concurrency.unique())):
    for mode, colour in (("off", "#C55A11"), ("on", "#2E75B6")):
        s = df[(df.concurrency == c) & (df.cache == mode)].sort_values("prefix_tokens")
        ax.plot(s.prefix_tokens, s.ttft_p50_ms, marker="o", color=colour, label=f"prefix caching {mode}")
    ax.set_title(f"{c} concurrent request{'s' if c > 1 else ''}")
    ax.set_xlabel("shared prefix (tokens)")
    ax.set_ylabel("median time to first token (ms)")
    ax.grid(alpha=0.3)
    ax.legend()
plt.tight_layout()
plt.savefig("ttft_prefix_caching.png", dpi=200)
print("saved ttft_prefix_caching.png")
