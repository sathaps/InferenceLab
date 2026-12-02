#!/usr/bin/env bash
# Run every workload against the server that is currently up.
# Usage: ./run.sh on|off   (restarts the server before each batch so no batch reuses another's cache)
set -euo pipefail
MODE=${1:-on}
MODEL=${MODEL:-Qwen/Qwen3-8B}
mkdir -p results metrics

for f in workloads/*.jsonl; do
  name=$(basename "$f" .jsonl)
  for c in 1 8; do
    tag="${MODE}_${name}_c${c}"
    ./serve.sh "$MODE" > /dev/null   # fresh server, empty prefix cache, for every batch
    curl -s localhost:8000/metrics | grep prefix_cache > "metrics/${tag}_before.txt" || true
    aiperf profile --model "$MODEL" --endpoint-type chat --streaming --url localhost:8000 --tokenizer "$MODEL" \
      --input-file "$f" --custom-dataset-type mooncake_trace \
      --concurrency "$c" --request-count 100 --warmup-request-count 2 \
      --artifact-dir "results/${tag}"
    curl -s localhost:8000/metrics | grep prefix_cache > "metrics/${tag}_after.txt" || true
  done
done
