#!/usr/bin/env bash
# Post 7: the same model in 16-bit (BF16) and 8-bit (FP8) weights, on two model sizes.
# For each of the four servers:
#   memory   weights size and KV cache size, read from vLLM's startup log (parse_startup.py)
#   speed    closed-loop sweep, 1,000 input and 300 output tokens per request
#   answers  GSM8K (1,319 grade-school maths questions, 5 examples in the prompt, exact-match score)
#            with lm-evaluation-harness, through the server's completions endpoint
# The FP8 models are the publisher's own FP8 checkpoints. FP8 needs a Hopper or newer GPU (H100).
# Usage: ./run.sh            (about 60 minutes on one H100 80 GB)
set -euo pipefail
cd "$(dirname "$0")"; source ../common/lib.sh
DUR=${DUR:-60}
LEVELS=${LEVELS:-"1 16 64 128"}
GSM_LIMIT=${GSM_LIMIT:-}                    # empty means all 1,319 questions
MODELS=${MODELS:-"Qwen/Qwen3-8B Qwen/Qwen3-8B-FP8 Qwen/Qwen3.8-27B Qwen/Qwen3.8-27B-FP8"}
mkdir -p results logs quality

for model in $MODELS; do
  label=$(basename "$model")
  extra=(--max-model-len 16384)
  [[ "$model" == *3.8-27B* ]] && extra+=(--limit-mm-per-prompt '{"image": 0, "video": 0}' --max-num-seqs 256)
  SERVE_LOG="logs/${label}_server.log" serve "$model" "${extra[@]}"
  gpu_log_start "logs/${label}_gpu.csv"
  for c in $LEVELS; do
    d="results/${label}_c${c}"
    write_meta "$d" model="$model" concurrency="$c" isl=1000 osl=300
    log "$label concurrency $c"
    bench "$d" "$model" --isl 1000 --isl-stddev 0 --osl 300 --osl-stddev 0 --concurrency "$c" \
      --benchmark-duration "$DUR" --benchmark-grace-period 60 --warmup-request-count "$c"
  done
  gpu_log_stop
  log "$label GSM8K"
  HF_HOME="$HOME/hf_eval" lm_eval --model local-completions --tasks gsm8k --num_fewshot 5 --batch_size 1 \
    --model_args "model=$model,base_url=http://localhost:$PORT/v1/completions,num_concurrent=64,max_retries=3,tokenized_requests=False,tokenizer_backend=None" \
    ${GSM_LIMIT:+--limit "$GSM_LIMIT"} --output_path "quality/$label" > "logs/${label}_gsm8k.txt" 2>&1 \
    || { echo "lm_eval failed for $label:"; tail -20 "logs/${label}_gsm8k.txt"; }
  grep -E "exact_match" "logs/${label}_gsm8k.txt" || true
  [ -z "${DRY_RUN:-}" ] && docker logs vllm > "logs/${label}_server.log" 2>&1
  stop_server
done
python3 ../common/collect.py results > summary.csv
python3 ../common/parse_startup.py logs > memory.csv && cat memory.csv
python3 quality.py quality > quality.csv && cat quality.csv
