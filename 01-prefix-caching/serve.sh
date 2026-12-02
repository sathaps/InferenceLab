#!/usr/bin/env bash
# Start vLLM with prefix caching on (default) or off.
# Usage: ./serve.sh on|off
set -euo pipefail
MODE=${1:-on}
MODEL=${MODEL:-Qwen/Qwen3-8B}
EXTRA=""
[ "$MODE" = "off" ] && EXTRA="--no-enable-prefix-caching"

docker rm -f vllm 2>/dev/null || true
docker run -d --name vllm --gpus all -p 8000:8000 --ipc=host \
  -v "$HOME/.cache/huggingface:/root/.cache/huggingface" \
  vllm/vllm-openai:latest \
  --model "$MODEL" --max-model-len 16384 --gpu-memory-utilization 0.90 --enable-prompt-tokens-details $EXTRA

echo "waiting for the server..."
until curl -sf localhost:8000/v1/models >/dev/null; do sleep 5; done
docker exec vllm python3 -c "import vllm; print('vllm', vllm.__version__)" | tee "server_${MODE}.txt"
echo "ready (prefix caching $MODE)"
