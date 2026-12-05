# 01 Prefix caching

Question: how much sooner does the first token arrive when many requests share the same long
prompt and the server keeps that prompt's KV cache instead of recomputing it?

## One command

```bash
./reproduce.sh
```

## Steps (one GPU with 48 GB or more)

```bash
pip install -r requirements.txt
python make_workload.py                 # writes workloads/shared_*.jsonl and unique_*.jsonl

./serve.sh off && ./run.sh off          # prefix caching off
./serve.sh on  && ./run.sh on           # prefix caching on (vLLM default)

python collect.py                       # summary.csv
python plot.py                          # ttft_prefix_caching.png
```

## What is compared

- Shared prefix of about 1,000, 4,000 and 8,000 tokens, followed by a short question that differs per request.
- Prefix caching off versus on, at 1 and 8 concurrent requests.
- The `unique_*` workloads give every request its own prefix of the same length, as a control:
  caching should not help there.
- `metrics/` keeps vLLM's prefix-cache counters before and after each run, to confirm the hits.
- `results/` keeps the measured numbers from the run used in the article.
