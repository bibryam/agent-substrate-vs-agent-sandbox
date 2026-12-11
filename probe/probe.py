"""A tiny stand-in for an agent. Standard library only.

The same file runs on both systems:

  python3 probe.py serve [port]      HTTP server (Substrate actor, or a background
                                     process inside an Agent Sandbox pod)
  python3 probe.py fetch URL [H=V..] one outbound GET, prints JSON
  python3 probe.py env PREFIX        prints the environment variables that start with PREFIX
  python3 probe.py call PORT PATH    POST to a local probe server, prints its JSON or the error

Server endpoints:
  GET  /readyz          liveness
  POST /count           bumps three counters and returns them:
                          memory  - a Python variable (survives only if the process survives)
                          volume  - a file under $DATA_DIR (a persistent volume)
                          rootfs  - a file under /tmp (the container filesystem)
  POST /fetch           body {"url": ..., "headers": {...}} -> one outbound GET
  GET  /env?prefix=X    environment variables that start with X
  GET  /whoami          hostname, pid and the kernel the code sees (/proc/version)
"""

import json
import os
import socket
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

DATA_DIR = os.environ.get("DATA_DIR", "/data")
STARTED = time.time()
MEMORY = 0


def _bump(path):
    try:
        with open(path) as f:
            n = int(f.read().strip() or 0)
    except (FileNotFoundError, ValueError):
        n = 0
    n += 1
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        f.write(str(n))
    return n


def kernel():
    try:
        with open("/proc/version") as f:
            return f.read().strip()
    except OSError as e:
        return str(e)


def count():
    global MEMORY
    MEMORY += 1
    return {
        "memory": MEMORY,
        "volume": _bump(os.path.join(DATA_DIR, "count")),
        "rootfs": _bump("/tmp/probe/count"),
        "pid": os.getpid(),
        "hostname": socket.gethostname(),
        "process_age_s": round(time.time() - STARTED, 1),
    }


def fetch(url, headers=None):
    req = urllib.request.Request(url, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=10) as r:
            return {"status": r.status, "body": r.read(4000).decode("utf-8", "replace")}
    except urllib.error.HTTPError as e:
        return {"status": e.code, "body": e.read(2000).decode("utf-8", "replace")}
    except Exception as e:  # network errors are the point of the probe
        return {"error": f"{type(e).__name__}: {e}"}


def env(prefix):
    return {k: v for k, v in os.environ.items() if k.startswith(prefix)}


class Handler(BaseHTTPRequestHandler):
    def _send(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}")

    def do_GET(self):
        u = urllib.parse.urlparse(self.path)
        if u.path == "/readyz":
            return self._send(200, {"ok": True})
        if u.path == "/env":
            q = urllib.parse.parse_qs(u.query)
            return self._send(200, env(q.get("prefix", [""])[0]))
        if u.path == "/whoami":
            return self._send(200, {"hostname": socket.gethostname(), "pid": os.getpid(), "kernel": kernel()})
        self._send(404, {"error": "not found"})

    def do_POST(self):
        if self.path == "/count":
            return self._send(200, count())
        if self.path == "/fetch":
            b = self._body()
            return self._send(200, fetch(b["url"], b.get("headers")))
        self._send(404, {"error": "not found"})

    def log_message(self, *args):
        pass


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "serve"
    if cmd == "serve":
        port = int(argv[2]) if len(argv) > 2 else 80
        ThreadingHTTPServer(("0.0.0.0", port), Handler).serve_forever()
    elif cmd == "fetch":
        headers = dict(h.split("=", 1) for h in argv[3:])
        print(json.dumps(fetch(argv[2], headers)))
    elif cmd == "call":
        req = urllib.request.Request(f"http://127.0.0.1:{argv[2]}{argv[3]}", method="POST")
        try:
            with urllib.request.urlopen(req, timeout=5) as r:
                print(r.read().decode())
        except Exception as e:
            print(json.dumps({"error": f"{type(e).__name__}: {e}"}))
    elif cmd == "env":
        print(json.dumps(env(argv[2] if len(argv) > 2 else "")))
    else:
        sys.exit(f"unknown command {cmd}")


if __name__ == "__main__":
    main(sys.argv)
