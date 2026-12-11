# 02. Isolation: opt-in RuntimeClass vs always gVisor or microVM

**Question:** what stands between the agent's code and the node?

| | Kubernetes Agent Sandbox | Agent Substrate |
|---|---|---|
| Boundary | Kubernetes `RuntimeClass`, if the template sets one | gVisor or microVM, always |
| Who chooses | The template author | The platform team, on the `WorkerPool` |
| Without any configuration | A plain container | gVisor |
| Where the runtime runs | On the node; you install gVisor or Kata behind a `RuntimeClass` | Inside the worker pod; Substrate fetches the runtime, one class per pool |
| What surrounds the sandbox | A dedicated pod | A shared worker pod that runs as root with `SYS_ADMIN` and `NET_ADMIN` |

## What we saw

```
Agent Sandbox (template sets no runtimeClassName)
  kernel seen by the code inside: Linux version 7.0.14-linuxkit ...
  node kernel:                    7.0.14-linuxkit

Substrate (pool sandboxClasses: [{"name":"gvisor"}])
  kernel seen by the code inside: Linux version 4.19.0-gvisor ...
  node kernel:                    7.0.14-linuxkit
```

Full output: [`results/2026-12-09/02-isolation.txt`](../../results/2026-12-09/02-isolation.txt)

## Run it

```bash
./comparisons/02-isolation/run.sh
```

Not tested: Agent Sandbox with gVisor or Kata installed, and Substrate's microVM class.

## Read from source, not tested here

Agent Substrate v1.0.1:

- A `WorkerPool` has exactly one sandbox class: "Exactly one entry is allowed today" (`api/infra/k8s/ate/v1/workerpool_types.go`).
- The worker image runs the runtime itself: `runsc` for gVisor, or Kata on Cloud Hypervisor for microVMs (`docs/concepts/architecture.md`).
- "The sandbox binaries themselves are not baked into the worker image. They come at runtime from the cluster-scoped `SandboxConfig`" (`docs/concepts/architecture.md`).
- Worker pods "still run as root with `SYS_ADMIN` and `NET_ADMIN`" (`docs/security/security.md`).
