#!/usr/bin/env bash
# Post 7: the GSM8K scores only, for each of the four servers (rerun after a failed scoring step).
# Usage: ./gsm8k.sh            (about 30 minutes on one H100 80 GB)
set -euo pipefail
cd "$(dirname "$0")"; source ../common/lib.sh
MODELS=${MODELS:-"Qwen/Qwen3-8B Qwen/Qwen3-8B-FP8 Qwen/Qwen3.8-27B Qwen/Qwen3.8-27B-FP8"}
mkdir -p logs quality
for model in $MODELS; do
  label=$(basename "$model")
  extra=(--max-model-len 16384)
  [[ "$model" == *3.8-27B* ]] && extra+=(--limit-mm-per-prompt '{"image": 0, "video": 0}' --max-num-seqs 256)
  serve "$model" "${extra[@]}"
  log "$label GSM8K"
  HF_HOME="$HOME/hf_eval" lm_eval --model local-completions --tasks gsm8k --num_fewshot 5 --batch_size 1 \
    --model_args "model=$model,base_url=http://localhost:$PORT/v1/completions,num_concurrent=64,max_retries=3,tokenized_requests=False,tokenizer_backend=None" \
    --output_path "quality/$label" > "logs/${label}_gsm8k.txt" 2>&1 \
    || { echo "lm_eval failed for $label:"; tail -20 "logs/${label}_gsm8k.txt"; }
  grep -E "exact_match" "logs/${label}_gsm8k.txt" || true
  stop_server
done
python3 quality.py quality > quality.csv && cat quality.csv
