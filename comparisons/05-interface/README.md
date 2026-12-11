# 05. Developer interface: an SDK vs HTTP to your own image

**Question:** how does your code tell the agent to do something?

| | Kubernetes Agent Sandbox | Agent Substrate |
|---|---|---|
| What ships | Python, Go and TypeScript SDKs; commands and files (tested with Python). Needs the runtime server or `sandboxd` inside the sandbox | Routing to your image; no exec or file API in core. The separate `agent-substrate/env` project (alpha) adds them |
| "Run this code" | `sandbox.commands.run(...)` | Whatever endpoint your image serves, or a layer above |
| Fits | An app that keeps the loop and ships code to a sandbox | An agent that runs inside the sandbox and receives messages |

## What we saw

```
Agent Sandbox
  sandbox = client.create_sandbox(warmpool="probe-pool", namespace="lab")
  sandbox.files.write("hello.py", 'print("hello world")\n')
  result = sandbox.commands.run("python3 hello.py")
  stdout='hello world\n' exit=0  (claim + write + run: 252 ms)

Substrate
  $ curl -X POST localhost:18601/count      (kubectl ate proxy -> router -> actor)
  {"memory": 1, "volume": 1, "rootfs": 1, ...}
  kubectl ate verbs: admin completion create delete get help logs proxy resume revert suspend top update
```

Full output: [`results/2026-12-09/05-interface.txt`](../../results/2026-12-09/05-interface.txt)

## Run it

```bash
./comparisons/05-interface/run.sh
```
