#!/usr/bin/env bash
# Post 2: what happens to throughput and tail latency as more requests share one GPU.
# Closed-loop concurrency sweep (a new request starts each time one finishes) on two model sizes,
# plus one run of the 8B model with vLLM's limit on running requests lowered to 32 (--max-num-seqs),
# which makes the extra requests wait in a queue.
# The 27B model runs at most 256 requests at once: it is a hybrid model, and each running request
# needs its own fixed-size state block for the linear-attention layers (325 fit on an H100).
# Each request: 2,000 input tokens and 512 output tokens, each prompt different (no shared prefix).
# Usage: ./run.sh            (about 50 minutes on one H100 80 GB)
set -euo pipefail
cd "$(dirname "$0")"; source ../common/lib.sh
DUR=${DUR:-90}                                   # measured seconds per point
LEVELS=${LEVELS:-"1 4 16 32 64 128 256"}
SMALL=${SMALL:-Qwen/Qwen3-8B}
LARGE=${LARGE:-Qwen/Qwen3.8-27B}
mkdir -p results logs

sweep() {   # sweep LABEL MODEL MAX_NUM_SEQS LEVELS
  local label=$1 model=$2 seqs=$3 levels=$4
  for c in $levels; do
    local d="results/${label}_c${c}"
    write_meta "$d" model="$model" label="$label" max_num_seqs="$seqs" concurrency="$c" isl=2000 osl=512
    log "$label concurrency $c"
    bench "$d" "$model" --isl 2000 --isl-stddev 0 --osl 512 --osl-stddev 0 \
      --concurrency "$c" --benchmark-duration "$DUR" --benchmark-grace-period 60 \
      --warmup-request-count "$c"
  done
}

for spec in "8b|$SMALL|1024" "8b_seqs32|$SMALL|32" "27b|$LARGE|256"; do
  IFS='|' read -r label model seqs <<< "$spec"
  levels=$LEVELS; [ "$label" = "8b_seqs32" ] && levels="16 64 128 256"
  extra=(--max-model-len 16384 --max-num-seqs "$seqs")
  [[ "$model" == *3.8-27B* ]] && extra+=(--limit-mm-per-prompt '{"image": 0, "video": 0}')
  SERVE_LOG="logs/${label}_server.log" serve "$model" "${extra[@]}"
  gpu_log_start "logs/${label}_gpu.csv"
  sweep "$label" "$model" "$seqs" "$levels"
  gpu_log_stop
  [ -z "${DRY_RUN:-}" ] && docker logs vllm > "logs/${label}_server.log" 2>&1
  stop_server
done
python3 ../common/collect.py results > summary.csv && cat summary.csv
