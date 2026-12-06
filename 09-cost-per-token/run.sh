#!/usr/bin/env bash
# Post 9: cost per million tokens on a rented GPU, at each load level, for a current mid-size model.
# Closed-loop sweep with 1,000 input and 300 output tokens per request (a typical chat or RAG turn).
# cost.py turns the measured throughput into dollars per million tokens at a given hourly price.
# Usage: ./run.sh            (about 20 minutes on one H100 80 GB)
#        GPU_PRICE=2.49 python3 cost.py      (redo the cost table at another hourly price)
set -euo pipefail
cd "$(dirname "$0")"; source ../common/lib.sh
MODEL=${MODEL:-Qwen/Qwen3.8-27B}
DUR=${DUR:-90}
LEVELS=${LEVELS:-"1 4 16 32 64 128"}
mkdir -p results logs

SERVE_LOG="logs/server.log" serve "$MODEL" --max-model-len 16384 --limit-mm-per-prompt '{"image": 0, "video": 0}' --max-num-seqs 256
gpu_log_start "logs/gpu.csv"
for c in $LEVELS; do
  d="results/self_c${c}"
  write_meta "$d" model="$MODEL" where=self_hosted concurrency="$c" isl=1000 osl=300
  log "self-hosted, concurrency $c"
  bench "$d" "$MODEL" --isl 1000 --isl-stddev 0 --osl 300 --osl-stddev 0 --concurrency "$c" \
    --benchmark-duration "$DUR" --benchmark-grace-period 60 --warmup-request-count "$c"
done
gpu_log_stop
[ -z "${DRY_RUN:-}" ] && docker logs vllm > logs/server.log 2>&1
stop_server
python3 ../common/collect.py results > summary.csv
python3 cost.py
