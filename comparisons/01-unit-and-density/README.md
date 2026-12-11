# 01. Unit and density: a whole pod vs a slot on a shared worker

**Question:** what do you hold after "create", and what does an idle one cost?

| | Kubernetes Agent Sandbox | Agent Substrate |
|---|---|---|
| What "create" gives you | A warm pod, adopted by your claim | A record in the database, suspended, no pod |
| Where it runs | Its own pod | A slot on a shared worker pod, only while awake |
| Is it a Kubernetes object? | Yes (`Sandbox`, `SandboxClaim`) | No; managed with `kubectl ate` |

## What we saw

```
Agent Sandbox, warm pool of 2
  sandbox 1: create_sandbox took 34 ms
  sandbox 2: create_sandbox took 20 ms
  sandbox 3: create_sandbox took 7198 ms      <- pool was empty, new pod
  3 claims -> 3 pods; the hostname inside each sandbox is the pod name

Substrate
  4 actors created -> all ACTOR_STATE_SUSPENDED, WORKER POD <none>
  first request to each: 121, 99, 237, 108 ms
  4 running actors on 1 worker pod, one runsc-sandbox process per actor
```

Full output: [`results/2026-12-09/01-unit-and-density.txt`](../../results/2026-12-09/01-unit-and-density.txt)

## Run it

```bash
./comparisons/01-unit-and-density/run.sh
```

The per-actor gVisor process check reads the node's process list through `docker exec`, so it only works on kind.
