# Shared helpers for the experiments. Source it from an experiment's run.sh:
#   source "$(dirname "$0")/../common/lib.sh"
# Settings that can be changed from the environment:
#   VLLM_IMAGE  the vLLM container image (setup.sh pins it and writes it to ~/.inferencelab_image)
#   PORT        the port the server listens on (8000)
#   GPU_UTIL    the share of GPU memory vLLM may use (0.90)

PORT=${PORT:-8000}
GPU_UTIL=${GPU_UTIL:-0.90}
if [ -z "${VLLM_IMAGE:-}" ] && [ -f "$HOME/.inferencelab_image" ]; then VLLM_IMAGE=$(cat "$HOME/.inferencelab_image"); fi
VLLM_IMAGE=${VLLM_IMAGE:-vllm/vllm-openai:v0.34.0}
HF_DIR=${HF_DIR:-$HOME/.cache/huggingface}
VLLM_CACHE_DIR=${VLLM_CACHE_DIR:-$HOME/.cache/vllm}
COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

log() { echo "[$(date +%H:%M:%S)] $*"; }

# serve MODEL [extra vLLM arguments...]
# Starts a fresh vLLM container and returns once it answers. The startup log is kept in $SERVE_LOG.
serve() {
  local model=$1; shift
  docker rm -f vllm > /dev/null 2>&1 || true
  if [ -n "${DRY_RUN:-}" ]; then
    python3 "$COMMON_DIR/mock_server.py" --port "$PORT" --model "$model" > "${SERVE_LOG:-/dev/null}" 2>&1 &
    echo $! > /tmp/mock_server.pid
  else
    docker run -d --name vllm --gpus all -p "$PORT:8000" --ipc=host \
      -v "$HF_DIR:/root/.cache/huggingface" -v "$VLLM_CACHE_DIR:/root/.cache/vllm" \
      ${HF_TOKEN:+-e HF_TOKEN="$HF_TOKEN"} \
      "$VLLM_IMAGE" --model "$model" --gpu-memory-utilization "$GPU_UTIL" \
      --enable-prompt-tokens-details "$@" > /dev/null
  fi
  wait_ready
  if [ -z "${DRY_RUN:-}" ] && [ -n "${SERVE_LOG:-}" ]; then docker logs vllm > "$SERVE_LOG" 2>&1; fi
}

wait_ready() {
  local t=0
  until curl -sf "localhost:$PORT/v1/models" > /dev/null; do
    sleep 1; t=$((t + 1))
    if [ -z "${DRY_RUN:-}" ] && ! docker ps -q -f name=vllm | grep -q .; then
      echo "vLLM stopped while starting. Error lines from its log:"
      docker logs vllm 2>&1 | grep -iE "error|exception|not supported|out of memory" | grep -v "^ *File " | tail -15
      return 1
    fi
    if [ $t -gt 1800 ]; then echo "vLLM did not start within 30 minutes"; return 1; fi
  done
  return 0
}

stop_server() {
  if [ -n "${DRY_RUN:-}" ]; then kill "$(cat /tmp/mock_server.pid)" 2> /dev/null || true; sleep 1
  else docker rm -f vllm > /dev/null 2>&1 || true; fi
}

# gpu_log_start FILE / gpu_log_stop : GPU memory, utilisation and power once a second
gpu_log_start() {
  if command -v nvidia-smi > /dev/null && [ -z "${DRY_RUN:-}" ]; then
    nvidia-smi --query-gpu=timestamp,memory.used,utilization.gpu,power.draw --format=csv,noheader,nounits -l 1 > "$1" &
    echo $! > /tmp/gpu_log.pid
  fi
}
gpu_log_stop() { [ -f /tmp/gpu_log.pid ] && kill "$(cat /tmp/gpu_log.pid)" 2> /dev/null; rm -f /tmp/gpu_log.pid; true; }

# write_meta DIR key=value ... : records the settings of one benchmark next to its results
write_meta() {
  local dir=$1; shift
  mkdir -p "$dir"
  python3 - "$dir/meta.json" "$@" << 'PY'
import json, sys
meta = dict(kv.split("=", 1) for kv in sys.argv[2:])
json.dump(meta, open(sys.argv[1], "w"), indent=1)
PY
}

# bench DIR MODEL [aiperf arguments...] : one AIPerf run against the local server, records kept per request
bench() {
  local dir=$1 model=$2; shift 2
  mkdir -p "$dir"
  curl -s "localhost:$PORT/metrics" > "$dir/server_metrics_before.txt" || true
  aiperf profile --model "$model" --tokenizer "$model" --endpoint-type chat --streaming \
    --url "localhost:$PORT" --export-level records --ui-type none --no-gpu-telemetry \
    --extra-inputs ignore_eos:true --extra-inputs '{"chat_template_kwargs": {"enable_thinking": false}}' \
    --random-seed 7 --artifact-dir "$dir" "$@" > "$dir/aiperf_console.txt" 2>&1 \
    || { echo "AIPerf failed for $dir; last lines:"; tail -20 "$dir/aiperf_console.txt"; return 1; }
  curl -s "localhost:$PORT/metrics" > "$dir/server_metrics_after.txt" || true
}
