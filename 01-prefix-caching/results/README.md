# Results (run of 2 December 2026)

NVIDIA RTX A6000 (48 GB), vLLM 0.34.0, Qwen/Qwen3-8B, AIPerf 0.14.0. 100 measured requests per row after 2 warm-up requests, 64 output tokens each. The server was restarted before every row.

- `latency_throughput.csv`: time to first token, time between tokens (ITL), request latency and throughput for all 24 combinations.
- `prefix_cache_counters.csv`: vLLM's `prefix_cache_queries` and `prefix_cache_hits` counters, read before and after each row (warm-up included).
