"""Build AIPerf input files for the prefix caching experiment.

Every request is a long shared prefix (a store's catalog and policy text) followed by a short
question that differs per request. The "shared" files reuse one prefix across all requests, which
is the case prefix caching is built for. The "unique" files give every request its own prefix of
the same length, so the cache has nothing to reuse; this is the control.
"""
import argparse, json, random
from pathlib import Path
from transformers import AutoTokenizer

QUESTIONS = [
    "Is item {n} in stock in the medium size?",
    "What is the return window for item {n}?",
    "Does item {n} ship to Canada?",
    "Summarise the warranty terms for item {n}.",
    "Which colours does item {n} come in?",
    "Can item {n} be gift wrapped?",
]

def catalog_text(tok, target_tokens, seed):
    rnd = random.Random(seed)
    lines, n = ["You are the support assistant for Kartwise, an online store. Use the catalog below."], 0
    while True:
        n += 1
        lines.append(
            f"Item {seed}-{n:05d}: {rnd.choice(['jacket','lamp','kettle','backpack','desk','speaker'])}, "
            f"price {rnd.randint(5, 900)}.{rnd.randint(0, 99):02d} dollars, stock {rnd.randint(0, 400)}, "
            f"ships in {rnd.randint(1, 9)} days, return window {rnd.choice([14, 30, 60])} days."
        )
        if n % 20 == 0 and len(tok.encode("\n".join(lines))) >= target_tokens:
            break
    # trim to the exact length
    ids = tok.encode("\n".join(lines), add_special_tokens=False)[:target_tokens]
    return tok.decode(ids)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default="Qwen/Qwen3-8B")
    ap.add_argument("--prefix-tokens", type=int, nargs="+", default=[1000, 4000, 8000])
    ap.add_argument("--requests", type=int, default=100)
    ap.add_argument("--output-length", type=int, default=64)
    ap.add_argument("--out", default="workloads")
    a = ap.parse_args()

    tok = AutoTokenizer.from_pretrained(a.model)
    out = Path(a.out); out.mkdir(exist_ok=True)
    for L in a.prefix_tokens:
        shared = catalog_text(tok, L, seed=1)
        for kind in ("shared", "unique"):
            path = out / f"{kind}_{L}.jsonl"
            with path.open("w") as f:
                for i in range(a.requests):
                    prefix = shared if kind == "shared" else catalog_text(tok, L, seed=1000 + i)
                    q = random.choice(QUESTIONS).format(n=f"1-{i+1:05d}")
                    f.write(json.dumps({"text_input": prefix + "\n\nQuestion: " + q,
                                        "output_length": a.output_length}) + "\n")
            print("wrote", path)

if __name__ == "__main__":
    main()
