# InferenceLab

Benchmark scripts behind the measured posts in my Tokenized System Design series on Substack
(https://sathappanalagusundaram.substack.com). Each folder holds one experiment: how to start the
server, the workload, the benchmark runs, and the scripts that turn the results into the numbers
and charts used in the post.

| Folder | Post | What it measures |
|---|---|---|
| `01-prefix-caching` | Caching and prefix/KV caching | Time to first token with prefix caching off and on, as the shared prompt grows |
| `02-continuous-batching` | Worker pools and continuous batching | Throughput and tail latency as more requests share one GPU, on two model sizes |
| `05-ttft-vs-itl` | Latency targets | Time to first token and time between tokens for mixed chat and long-prompt traffic, at several scheduler token budgets |
| `07-quantization` | Compression and quantization | Memory, throughput and GSM8K score with 16-bit and 8-bit (FP8) weights, on two model sizes |
| `09-cost-per-token` | Capacity planning | Cost per million tokens on a rented GPU at each load level, and latency against a hosted API for the same model |
| `10-cold-start` | Autoscaling | Seconds until a new GPU replica answers, and where that time goes |

`common/` holds the shared pieces: starting the vLLM server, one AIPerf run, and the scripts that
turn the exports into CSV files. Each experiment's `run.sh` describes its design at the top.

## Running the single-GPU experiments

On one H100 80 GB with Docker and the NVIDIA container toolkit:

```bash
./setup.sh && source ~/venv/bin/activate
./session.sh 2>&1 | tee session.log      # posts 10, 2, 5, 9 and 7, about 4 hours
```

`session.sh` ends by packing all results into one file in the home folder. Each experiment can also
run alone (`./02-continuous-batching/run.sh`). `DRY_RUN=1` runs any script against a small stand-in
server (`common/mock_server.py`) to check it without a GPU; its numbers mean nothing.

Tools: vLLM as the server, NVIDIA AIPerf as the load generator and lm-evaluation-harness for answer
quality. The GPU, models and exact versions are recorded with each result set.
