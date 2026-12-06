#!/usr/bin/env bash
# Run all single-GPU experiments in one go and pack the results.
# Order: cold starts first (they need a machine that has not downloaded the models yet), then
# posts 2, 5, 9 and 7. One experiment failing does not stop the others.
# Usage: ./session.sh 2>&1 | tee session.log      (about 3.5 to 4 hours on one H100 80 GB)
set -uo pipefail
cd "$(dirname "$0")"
EXPERIMENTS=${EXPERIMENTS:-"10-cold-start 02-continuous-batching 05-ttft-vs-itl 09-cost-per-token 07-quantization"}
for e in $EXPERIMENTS; do
  echo "==== $e started $(date +%H:%M:%S)"
  if "./$e/run.sh"; then echo "==== $e finished $(date +%H:%M:%S)"; else echo "==== $e FAILED $(date +%H:%M:%S)"; fi
done
docker rm -f vllm > /dev/null 2>&1 || true
./pack.sh
