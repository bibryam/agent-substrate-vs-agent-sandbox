# 04. Lifecycle: what survives a pause, and who wakes it

**Question:** the agent pauses for a human. What survives, how long do pause and wake take, and what happens to the pod or process?

| | Kubernetes Agent Sandbox | Agent Substrate |
|---|---|---|
| Suspend does | Deletes the pod, keeps the volume | Snapshots the actor, frees its slot; the worker pod stays |
| What can survive | The volume | The volume, or also filesystem and process memory (template choice) |
| Who wakes it | A caller, through the API | The next request to the actor |

## What we saw

A background process keeps three counters: one in memory, one on the volume, one on the container filesystem.

```
Agent Sandbox
  while suspended: pods=<none>  PVC=Bound
  after resume:    new pod; old process gone; file outside the volume gone
  counters after restarting the process: memory=1  volume=4  rootfs=1

Substrate, MEMORY snapshot
  while suspended: SUSPENDED, no gVisor process, worker pods=1
  next request (nobody called resume): RUNNING
  counters: memory=4  volume=4  rootfs=4

Substrate, VOLUMES snapshot
  counters: memory=1  volume=4  rootfs=1
```

Medians over 10 cycles:

| | Agent Sandbox | Substrate, MEMORY | Substrate, VOLUMES |
|---|---|---|---|
| Suspend returns after | 1751 ms | 136 ms | 123 ms |
| Back to answering | 932 ms to a Ready pod, then the process must start | 103 ms to the first response | 1499 ms to the first response |

Full output: [`results/2026-12-09/04-lifecycle.txt`](../../results/2026-12-09/04-lifecycle.txt)

## Run it

```bash
RUNS=10 ./comparisons/04-lifecycle/run.sh
```

How to read the timings:

- The Substrate suspend time is a CLI call, and about 85 ms of it is CLI overhead (the step prints a baseline).
- Substrate's suspend returns before the snapshot upload finishes; the Agent Sandbox SDK call waits until the pod is gone.
- With a VOLUMES snapshot both systems start the process again, so their wake times are of the same order.

Not tested: Agent Sandbox's memory and filesystem snapshots on GKE, which use GKE's pod snapshot feature and are not part of the open-source controller.
