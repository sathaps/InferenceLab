# InferenceLab

Benchmark scripts behind the measured posts in my Tokenized System Design series on Substack
(https://sathappanalagusundaram.substack.com). Each folder holds one experiment: how to start the
server, the workload, the benchmark runs, and the scripts that turn the results into the numbers
and charts used in the post.

| Folder | Post | What it measures |
|---|---|---|
| `01-prefix-caching` | Caching and prefix/KV caching | Time to first token with prefix caching off and on, as the shared prompt grows |

Setup used for the measurements: one rented data-center GPU (48 GB class), vLLM serving an 8B
open-weight model, and NVIDIA AIPerf as the load generator. Exact versions are recorded with each
result set.
