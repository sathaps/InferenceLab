"""A stand-in for the vLLM OpenAI server, used only to test the scripts without a GPU (DRY_RUN=1).

It streams fake tokens with a small delay, answers /v1/models, /v1/completions and /metrics, and
prints startup lines shaped like vLLM's so the log parsers can be tested too. Nothing it returns
is a measurement.
"""
import argparse, asyncio, json, random, time
import uvicorn
from fastapi import FastAPI, Request
from fastapi.responses import PlainTextResponse, StreamingResponse

ap = argparse.ArgumentParser()
ap.add_argument("--port", type=int, default=8000)
ap.add_argument("--model", default="mock")
args = ap.parse_args()

print("INFO Loading weights took 3.21 seconds", flush=True)
print("INFO Model loading took 15.26 GiB memory and 4.02 seconds", flush=True)
print("INFO torch.compile takes 11.50 s in total", flush=True)
print("INFO GPU KV cache size: 340,112 tokens", flush=True)
print("INFO Graph capturing finished in 6 secs, took 0.52 GiB", flush=True)

app = FastAPI()
counters = {"prompt": 0, "gen": 0, "req": 0}


@app.get("/v1/models")
def models():
    return {"object": "list", "data": [{"id": args.model, "object": "model"}]}


@app.get("/health")
def health():
    return {}


@app.get("/metrics", response_class=PlainTextResponse)
def metrics():
    return (f'vllm:prompt_tokens_total{{model_name="{args.model}"}} {counters["prompt"]}\n'
            f'vllm:generation_tokens_total{{model_name="{args.model}"}} {counters["gen"]}\n'
            f'vllm:request_success_total{{model_name="{args.model}"}} {counters["req"]}\n'
            f'vllm:num_preemptions_total{{model_name="{args.model}"}} 0\n')


@app.post("/v1/chat/completions")
async def chat(req: Request):
    body = await req.json()
    n = int(body.get("max_tokens") or body.get("max_completion_tokens") or 16)
    prompt_len = sum(len(str(m.get("content", ""))) for m in body["messages"]) // 4
    counters["req"] += 1; counters["prompt"] += prompt_len; counters["gen"] += n
    rid = f"chatcmpl-{random.randint(0, 10**9)}"

    async def gen():
        await asyncio.sleep(0.02 + prompt_len / 200000)
        for i in range(n):
            chunk = {"id": rid, "object": "chat.completion.chunk", "created": int(time.time()), "model": args.model,
                     "choices": [{"index": 0, "delta": {"content": " tok"}, "finish_reason": None}]}
            yield f"data: {json.dumps(chunk)}\n\n"
            await asyncio.sleep(0.002)
        last = {"id": rid, "object": "chat.completion.chunk", "created": int(time.time()), "model": args.model,
                "choices": [{"index": 0, "delta": {}, "finish_reason": "length"}],
                "usage": {"prompt_tokens": prompt_len, "completion_tokens": n, "total_tokens": prompt_len + n}}
        yield f"data: {json.dumps(last)}\n\n"
        yield "data: [DONE]\n\n"

    return StreamingResponse(gen(), media_type="text/event-stream")


@app.post("/v1/completions")
async def completions(req: Request):
    body = await req.json()
    prompts = body["prompt"] if isinstance(body["prompt"], list) else [body["prompt"]]
    await asyncio.sleep(0.01)
    return {"id": "cmpl-1", "object": "text_completion", "model": args.model,
            "choices": [{"index": i, "text": " The answer is 42.\n\nQuestion:", "finish_reason": "stop", "logprobs": None}
                        for i, _ in enumerate(prompts)],
            "usage": {"prompt_tokens": 10, "completion_tokens": 8, "total_tokens": 18}}


uvicorn.run(app, host="0.0.0.0", port=args.port, log_level="warning")
