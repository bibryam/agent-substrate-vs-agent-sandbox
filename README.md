# Agent Substrate vs Kubernetes Agent Sandbox

Source code for an upcoming blog post that compares two Kubernetes-native ways
to run AI agents: [Agent Substrate](https://github.com/agent-substrate/substrate) and
[Kubernetes Agent Sandbox](https://github.com/kubernetes-sigs/agent-sandbox).

![Overview of the differences: unit, isolation, network, identity, suspend and resume, interface](images/overview.png)

Each comparison asks one question, runs the same small stand-in agent on both
systems, and saves the raw output. Nothing here is a benchmark; the point is to
show what each system does, with output you can reproduce.

Disclosure: I work on [kagent](https://kagent.dev/), which runs agents on Substrate.

## Summary

| | Kubernetes Agent Sandbox | Agent Substrate | Tested in |
|---|---|---|---|
| What you hold | A whole pod | A slot on a shared worker, only while awake | [01](comparisons/01-unit-and-density/) |
| Idle cost | The pod's CPU and memory, until you suspend or delete it | A snapshot in object storage | [01](comparisons/01-unit-and-density/) |
| Isolation | Opt-in `RuntimeClass` | Always gVisor or microVM | [02](comparisons/02-isolation/) |
| Egress | IP-based NetworkPolicy per template | Hostname policy per actor, default deny | [03](comparisons/03-network/) |
| Credentials | In the pod | Added at the gateway | [03](comparisons/03-network/) |
| Identity | The pod's service account, shared per template | Per actor: SPIFFE certificate and signed tokens | [07](comparisons/07-identity/) |
| Suspend keeps | The volume | Volume, filesystem and memory (your choice) | [04](comparisons/04-lifecycle/) |
| Wake | An API call, new pod | The next request, any worker | [04](comparisons/04-lifecycle/) |
| Developer surface | Python, Go and TypeScript SDKs, exec, files | HTTP to your image, or a layer above such as kagent | [05](comparisons/05-interface/) |
| Install | A controller and a router | A platform with a database and object storage | [06](comparisons/06-operations/) |

## Comparisons

| # | Question | Folder |
|---|---|---|
| 01 | What do you hold after "create", and what does an idle one cost? | [`comparisons/01-unit-and-density`](comparisons/01-unit-and-density/) |
| 02 | What stands between the agent's code and the node? | [`comparisons/02-isolation`](comparisons/02-isolation/) |
| 03 | What can the agent reach, and can it read the token? | [`comparisons/03-network`](comparisons/03-network/) |
| 04 | What survives a pause, and who wakes it? | [`comparisons/04-lifecycle`](comparisons/04-lifecycle/) |
| 05 | How does your code tell the agent to do something? | [`comparisons/05-interface`](comparisons/05-interface/) |
| 06 | What runs on each cluster before any agent exists? | [`comparisons/06-operations`](comparisons/06-operations/) |
| 07 | Who is this agent, to the systems it calls? | [`comparisons/07-identity`](comparisons/07-identity/) |

Each folder has a short README with the finding and a `run.sh`.

## Versions

Two runs are recorded: `results/2026-12-09` (quoted in comparison READMEs 01 to 06) and `results/2026-12-11` (a re-run on the same clusters, which also added comparison 07).

| | Version used for `results/` |
|---|---|
| Kubernetes Agent Sandbox, with the extensions and the `sandbox-router` | v1.0.13, on a kind cluster |
| Agent Substrate, with the egress gateway and the `k8s.io` credential provider | main build `ec994c9c` (2 Dec 2026), on a kind cluster |

## Run it

You need both projects already installed; these scripts install neither. You
also need `kubectl`, the `kubectl ate` plugin, `docker`, `uv`, `curl`, `nc` and
`envsubst`. The Substrate cluster must pull from a registry you can push to
(`PROBE_REPO`, default `localhost:5001/lab-probe`, the kind local registry).

```bash
export AS_KUBECONFIG=~/.kube/config AS_CONTEXT=kind-agent-sandbox SUB_CONTEXT=kind-ate
./setup.sh               # lab resources only: namespaces, templates, pools, a fake Secret
./run-all.sh             # every comparison; output saved to results/<date>/
./teardown.sh            # removes what setup.sh created
```

Or run one comparison: `./comparisons/04-lifecycle/run.sh`. `RUNS=10` sets how
often the timing steps repeat; the report shows the median and the raw values.
The other settings are in [`env.sh`](env.sh).

### What setup.sh creates

| Agent Sandbox cluster | Substrate cluster |
|---|---|
| namespace `lab` | namespace and atespace `lab`, namespace `lab-secrets` |
| `SandboxTemplate` `probe` (default NetworkPolicy, no `runtimeClassName`, PVC at `/data`, `GITHUB_TOKEN` from a Secret) | `WorkerPool` `lab`: one gVisor worker pod with room for eight 250m/256Mi actors |
| `SandboxWarmPool` `probe-pool`, 2 replicas | ActorTemplates `probe-memory` (MEMORY snapshots) and `probe-volumes` (VOLUMES snapshots) |
| Secret `github` with a fake token | the same fake token in `lab-secrets/github`, and one grant in the credential provider's namespace policy (`lab` to `lab-secrets`) |

### How to read the timings

They are wall-clock times from a laptop (Apple silicon, kind in Docker).
Agent Sandbox times are SDK calls that wait for the `Suspended` or `Ready`
condition. Substrate times are `kubectl ate` CLI calls (each one sets up its
own port-forward, so compare with the `get actor` baseline the step prints)
and `curl` through `kubectl ate proxy`. Substrate's suspend is asynchronous by
default: it returns before the snapshot upload finishes.

## Layout

```
.
├── comparisons/            one folder per question
│   └── NN-name/
│       ├── README.md       the finding, with an excerpt of the output
│       └── run.sh          runs both sides and prints them one after the other
├── results/<date>/         raw output of each run
├── probe/                  the stand-in agent (one Python file and a Dockerfile)
├── manifests/              what setup.sh applies, per project
├── lib/                    shared shell helpers and the Agent Sandbox SDK calls
├── images/                 the overview image
├── background/             optional, self-contained: Agent Sandbox vs plain Kubernetes
├── env.sh                  cluster contexts and settings
└── setup.sh, run-all.sh, teardown.sh
```

## Adding a comparison

1. Create `comparisons/NN-name/run.sh`. Start it with
   `source "$(dirname "$0")/../../lib/lib.sh"` and use the helpers there
   (`ask` and `as_py` for Agent Sandbox; `subk`, `ate`, `proxy` and `probe` for Substrate).
2. If it needs new resources, add them to `manifests/` and `setup.sh`, and remove them in `teardown.sh`.
3. Run it through `./run-all.sh` so the output lands in `results/<date>/`.
4. Add a `README.md` with the question, a three-row table, and an excerpt of the output.
5. Add a row to the tables above.

## Not compared yet

These come from reading source, not from a run, so they are candidates and not findings:

- Which request headers reach the agent through each router.
- What happens when a warm pool or a worker pool runs out of capacity.
- How long a request is held while a suspended actor resumes, and what the caller gets on timeout.

## Optional: Agent Sandbox vs plain Kubernetes

[`background/agent-sandbox-vs-plain-kubernetes`](background/agent-sandbox-vs-plain-kubernetes/) is a separate,
self-contained demo and not part of the comparison above. It builds the same Hello World twice on local
kind clusters: once with Agent Sandbox, and once with only built-in Kubernetes resources (a StatefulSet, a
ReplicaSet as the warm pool, NetworkPolicies and a small claim script). It shows what Agent Sandbox adds over
plain Kubernetes. It does not use Substrate.

## License

Apache-2.0, see [LICENSE](LICENSE). The Kubernetes Agent Sandbox and Agent Substrate logos in the
overview image belong to their projects and are used only to identify them.
