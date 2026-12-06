#!/usr/bin/env bash
# Post 10: how long a new GPU replica takes before it can answer, and where that time goes.
# Run this first on a fresh machine, so the first start of each model really downloads it.
# For each model, four starts:
#   cold          weights not on disk yet, compile cache empty (a brand-new node)
#   disk_warm     weights on disk but not in memory (page cache dropped), compile cache empty
#   compile_warm  as disk_warm, with vLLM's compile cache from an earlier start
#   eager         as compile_warm, with torch.compile and CUDA graphs switched off (--enforce-eager)
# For each start: seconds until the server answers, then the first request's time to first token
# and a second request's, and vLLM's own breakdown from its log (parsed by parse_startup.py).
# Usage: ./run.sh            (about 30 minutes on one H100 80 GB, most of it downloads and loading)
set -euo pipefail
cd "$(dirname "$0")"; source ../common/lib.sh
MODELS=${MODELS:-"Qwen/Qwen3-8B Qwen/Qwen3.8-27B"}
mkdir -p logs
echo "model,start,ready_s,first_ttft_s,first_total_s,second_ttft_s" > starts.csv

drop_page_cache() { [ -z "${DRY_RUN:-}" ] && sudo sh -c 'sync; echo 3 > /proc/sys/vm/drop_caches'; true; }

if [ -z "${DRY_RUN:-}" ]; then
  if docker image inspect "$VLLM_IMAGE" > /dev/null 2>&1; then
    echo "image already present, pull not timed" > logs/image_pull.txt
  else
    t0=$(date +%s.%N); docker pull -q "$VLLM_IMAGE" > /dev/null; t1=$(date +%s.%N)
    echo "image pull seconds: $(python3 -c "print(round($t1 - $t0, 1))")" | tee logs/image_pull.txt
    docker image inspect "$VLLM_IMAGE" --format 'image size bytes: {{.Size}}' | tee -a logs/image_pull.txt
  fi
fi

start_once() {   # start_once MODEL LABEL COMPILE_DIR [extra vLLM args...]
  local model=$1 label=$2 cdir=$3; shift 3
  local name; name=$(basename "$model")
  local extra=(--max-model-len 16384)
  [[ "$model" == *3.8-27B* ]] && extra+=(--limit-mm-per-prompt '{"image": 0, "video": 0}' --max-num-seqs 256)
  log "$name: $label"
  local t0 t1; t0=$(date +%s.%N)
  VLLM_CACHE_DIR=$cdir SERVE_LOG="logs/${name}_${label}_server.log" serve "$model" "${extra[@]}" "$@"
  t1=$(date +%s.%N)
  local first second
  first=$(python3 ../common/first_token.py "$model" "$PORT")
  second=$(python3 ../common/first_token.py "$model" "$PORT" | cut -d' ' -f1)
  echo "$name,$label,$(python3 -c "print(round($t1 - $t0, 1))"),${first// /,},$second" | tee -a starts.csv
  [ -z "${DRY_RUN:-}" ] && docker logs vllm > "logs/${name}_${label}_server.log" 2>&1
  stop_server
}

for model in $MODELS; do
  name=$(basename "$model")
  warm=$(mktemp -d "$HOME/vllm_cache_${name}_XXXX")
  if [ -z "${DRY_RUN:-}" ] && [ -d "$HF_DIR/hub/models--${model/\//--}" ]; then
    echo "$name is already on disk: skipping the cold start"
  else
    start_once "$model" cold "$warm"
  fi
  drop_page_cache; start_once "$model" disk_warm "$(mktemp -d)"
  [ -n "$(ls -A "$warm")" ] || { drop_page_cache; start_once "$model" fill_cache "$warm" > /dev/null; }
  drop_page_cache; start_once "$model" compile_warm "$warm"
  drop_page_cache; start_once "$model" eager "$warm" --enforce-eager
done
sed -i '/,fill_cache,/d' starts.csv; rm -f logs/*_fill_cache_server.log
python3 ../common/parse_startup.py logs > startup_breakdown.csv
cat starts.csv; cat startup_breakdown.csv
