#!/usr/bin/env bash
# Post 9: the same model through a hosted API, with the same prompts, for a latency comparison.
# Needs an API key in HOSTED_API_KEY (never written to disk by this script).
# Sends 30, 24 and 96 requests at 1, 4 and 16 simultaneous requests: 150 requests and about
# 200,000 tokens, which costs well under one dollar at the provider's list price.
# Usage: read -s HOSTED_API_KEY && export HOSTED_API_KEY && ./hosted.sh
set -euo pipefail
cd "$(dirname "$0")"; source ../common/lib.sh
: "${HOSTED_API_KEY:?set HOSTED_API_KEY first}"
HOSTED_URL=${HOSTED_URL:-https://api.deepinfra.com}
HOSTED_PATH=${HOSTED_PATH:-/v1/openai/chat/completions}
HOSTED_MODEL=${HOSTED_MODEL:-Qwen/Qwen3.8-27B}
TOKENIZER=${TOKENIZER:-Qwen/Qwen3.8-27B}
mkdir -p results

for c in 1 4 16; do
  d="results/hosted_c${c}"
  write_meta "$d" model="$HOSTED_MODEL" where=hosted provider="$HOSTED_URL" concurrency="$c" isl=1000 osl=300
  n=$(( c < 4 ? 30 : c * 6 ))
  log "hosted, concurrency $c, $n requests"
  aiperf profile --model "$HOSTED_MODEL" --tokenizer "$TOKENIZER" --endpoint-type chat --streaming \
    --url "$HOSTED_URL" --custom-endpoint "$HOSTED_PATH" --api-key "$HOSTED_API_KEY" \
    --isl 1000 --isl-stddev 0 --osl 300 --osl-stddev 0 --concurrency "$c" --request-count "$n" \
    --warmup-request-count 2 --export-level records --ui-type none --no-gpu-telemetry --no-server-metrics \
    --extra-inputs ignore_eos:true --extra-inputs '{"chat_template_kwargs": {"enable_thinking": false}}' \
    --random-seed 7 --artifact-dir "$d" > "$d/aiperf_console.txt" 2>&1 \
    || { echo "AIPerf failed; last lines:"; tail -20 "$d/aiperf_console.txt"; exit 1; }
  grep -iE "time to first token|inter token latency|output token throughput" "$d/aiperf_console.txt" | head -3 || true
done
# keep the key out of the saved settings
{ grep -rl "$HOSTED_API_KEY" results 2> /dev/null || true; } | xargs -r sed -i "s/$HOSTED_API_KEY/REDACTED/g"
python3 ../common/collect.py results > summary.csv
