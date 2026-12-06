"""Send one short streamed request and print the seconds to the first token and to the last one.
Usage: python3 first_token.py MODEL [PORT]
"""
import json, sys, time, urllib.request

model, port = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else "8000")
body = json.dumps({"model": model, "messages": [{"role": "user", "content": "Name three primary colours."}],
                   "max_tokens": 32, "stream": True,
                   "chat_template_kwargs": {"enable_thinking": False}}).encode()
req = urllib.request.Request(f"http://localhost:{port}/v1/chat/completions", body, {"Content-Type": "application/json"})
t0 = time.time(); first = None
with urllib.request.urlopen(req, timeout=600) as r:
    for line in r:
        if line.startswith(b"data: ") and b'"content"' in line and first is None:
            first = time.time() - t0
print(f"{first:.3f} {time.time() - t0:.3f}")
