#!/usr/bin/env bash
# Prepare a fresh GPU machine for the experiments: Python tools, the pinned vLLM image, and a
# record of the versions used (env.txt).
# Usage: ./setup.sh && source ~/venv/bin/activate
set -euo pipefail
cd "$(dirname "$0")"
VLLM_IMAGE=${VLLM_IMAGE:-vllm/vllm-openai:v0.34.0}
echo "$VLLM_IMAGE" > "$HOME/.inferencelab_image"

python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' \
  || { echo "AIPerf needs Python 3.11 or newer; use the Lambda Stack 24.04 image"; exit 1; }
python3 -m venv --system-site-packages "$HOME/venv" 2> /dev/null \
  || { sudo apt-get install -y -q python3-venv > /dev/null && python3 -m venv --system-site-packages "$HOME/venv"; }
"$HOME/venv/bin/pip" install -q --upgrade pip
"$HOME/venv/bin/pip" install -q -r requirements.txt

{
  echo "date: $(date -u +%Y-%m-%dT%H:%MZ)"
  nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader | sed 's/^/gpu: /'
  echo "vllm image: $VLLM_IMAGE"
  echo "aiperf: $("$HOME/venv/bin/aiperf" --version 2>/dev/null)"
  echo "lm-eval: $("$HOME/venv/bin/pip" show lm_eval 2>/dev/null | awk '/^Version/{print $2}')"
} > env.txt
cat env.txt
echo "setup done"
