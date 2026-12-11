# Agent Sandbox Hello World, two ways

Optional background, separate from the main comparison in this repository. Nothing here uses Agent Substrate.

The same demo built twice on a local kind cluster: once with
[Agent Sandbox](https://github.com/kubernetes-sigs/agent-sandbox) and once with plain Kubernetes.
Compare them to see what Agent Sandbox adds over the resources Kubernetes already has.

Everything needed is in this folder. Each version creates its own kind cluster and deletes it again with `down.sh`.
`agent-sandbox/manifests/00-agent-sandbox-v1.0.13.yaml` is the Agent Sandbox v1.0.13 install manifest (core and extensions), included so the demo needs no other download.

| Folder | Built with | kind cluster |
|---|---|---|
| [`agent-sandbox/`](agent-sandbox/README.md) | Agent Sandbox v1.0.13: `Sandbox`, `SandboxTemplate`, `SandboxWarmPool`, `SandboxClaim` | `sandbox-hello` |
| [`manual/`](manual/README.md) | Plain Kubernetes: `StatefulSet`, `ReplicaSet`, `NetworkPolicy`, kubectl | `sandbox-manual` |

## Quick start

```bash
cd agent-sandbox   # or: cd manual
./up.sh            # create the kind cluster
./demo.sh          # run all steps
./down.sh          # delete the cluster
```

Prerequisites: Docker, kind, kubectl. Each folder writes its own `kubeconfig`; your current kubectl context is not changed.

## The app

A small HTTP server that answers:

```
Hello, World from sandbox pod <name> | visit #<n> (on disk) | process booted <time>
```

The visit counter is stored on disk and the boot time is in memory, so each restart shows what survived.

## What the demo does

```
 1-4  one sandbox                         5-7  warm pool + claim

  client ──DNS──> sandbox "hello"           template ──> pool (2 running, unused)
                   ├─ pod                                  │ claim takes one (~0.2s)
                   ├─ headless Service                     ▼
                   └─ PVC  (counter)        client ──> claimed sandbox
                                                           │ release
  suspend: pod deleted, PVC kept                           ▼
  resume:  new pod, same name/DNS/PVC       deleted; pool refills to 2
```

## How the two versions map

```
agent-sandbox/                          manual/
─────────────────────────────           ──────────────────────────────────────────
Sandbox                           ──>   StatefulSet (1 replica) + headless Service
operatingMode: Suspended/Running  ──>   kubectl scale --replicas=0/1
SandboxTemplate + SandboxWarmPool ──>   ReplicaSet of pods labelled state=idle
SandboxClaim                      ──>   claim.sh (relabel an idle pod to state=claimed)
template NetworkPolicy            ──>   2 hand-written NetworkPolicies
```

Both produce the same output; see each folder's `demo-output.txt`.
[`manual/README.md`](manual/README.md) lists what the manual version cannot do.
