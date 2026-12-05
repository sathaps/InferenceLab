#!/usr/bin/env bash
# Run the whole prefix caching experiment in one command, on a machine with one 48 GB GPU and Docker.
# Usage: ./reproduce.sh
set -euo pipefail
cd "$(dirname "$0")"

pip install -q -r requirements.txt
python make_workload.py        # workloads/shared_*.jsonl and unique_*.jsonl

./run.sh off                   # every batch with prefix caching off (restarts the server per batch)
./run.sh on                    # the same batches with prefix caching on

python collect.py              # summary.csv
python plot.py                 # ttft_prefix_caching.png
docker rm -f vllm > /dev/null 2>&1 || true
echo "done: summary.csv and ttft_prefix_caching.png"
