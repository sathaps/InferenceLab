#!/usr/bin/env bash
# Post 5: time to first token and time between tokens, and how one scheduler setting trades them.
# Traffic mixes two kinds of request at a fixed arrival rate (random arrivals, Poisson):
#   chat: 1,000 input tokens, 400 output tokens (80% of requests)
#   long: 30,000 input tokens (a long document or context), 64 output tokens (20%)
# The setting under test is vLLM's token budget per scheduler step (--max-num-batched-tokens).
# Long prompts are split into chunks that fit the budget, so a small budget protects the time
# between tokens of running chats and a large one gets long prompts to their first token sooner.
# A chat-only run at the same rate is the baseline. Before each measured run, a discarded warm-up
# run with the same traffic lets vLLM finish compiling kernels for the new batch shapes.
# Usage: ./run.sh            (about 30 minutes on one H100 80 GB)
set -euo pipefail
cd "$(dirname "$0")"; source ../common/lib.sh
MODEL=${MODEL:-Qwen/Qwen3-8B}
DUR=${DUR:-120}
RATES=${RATES:-"2 4"}                       # requests per second
BUDGETS=${BUDGETS:-"512 2048 8192 32768"}   # tokens per scheduler step
MIX="1000,400:80;30000,64:20"
mkdir -p results logs warmup

for b in $BUDGETS; do
  SERVE_LOG="logs/budget${b}_server.log" serve "$MODEL" --max-model-len 32768 --max-num-batched-tokens "$b"
  for r in $RATES; do
    log "warm-up, budget $b, rate $r"
    bench "warmup/mixed_budget${b}_rate${r}" "$MODEL" --seq-dist "$MIX" --request-rate "$r" --concurrency 256 \
      --request-count 60
    d="results/mixed_budget${b}_rate${r}"
    write_meta "$d" model="$MODEL" traffic=mixed budget="$b" rate="$r"
    log "budget $b, rate $r"
    bench "$d" "$MODEL" --seq-dist "$MIX" --request-rate "$r" --concurrency 256 \
      --benchmark-duration "$DUR" --benchmark-grace-period 90 --warmup-request-count 10
    if [ "$b" = "2048" ]; then
      d="results/chatonly_budget${b}_rate${r}"
      write_meta "$d" model="$MODEL" traffic=chat_only budget="$b" rate="$r"
      log "chat only, budget $b, rate $r"
      bench "$d" "$MODEL" --isl 1000 --isl-stddev 0 --osl 400 --osl-stddev 0 --request-rate "$r" --concurrency 256 \
        --benchmark-duration "$DUR" --benchmark-grace-period 90 --warmup-request-count 10
    fi
  done
  stop_server
done
python3 ../common/collect.py results > summary.csv
python3 split.py results > by_kind.csv && cat by_kind.csv
