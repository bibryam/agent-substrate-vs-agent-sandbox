# 06. Operations: a controller vs a platform

**Question:** what runs on each cluster before any agent exists?

| | Kubernetes Agent Sandbox | Agent Substrate |
|---|---|---|
| Developers talk to | The Kubernetes API (CRDs, or the SDK, which creates them) | Substrate's gRPC API (`kubectl ate`), not the Kubernetes API |
| Control plane pods | Controller, router | API server, controller, identity provider, router, egress gateway, credential provider, node agent |
| State | Kubernetes API, 4 CRDs | PostgreSQL and object storage; actors and templates are not CRDs (3 CRDs for pools and config) |
| Elevated pods | None in the project itself | Workers run as root with `SYS_ADMIN` and `NET_ADMIN`; AppArmor and seccomp unconfined |

In this lab all of Substrate's components ran as pods in the cluster.

## What we saw

```
Agent Sandbox, namespace agent-sandbox-system
  agent-sandbox-controller (1), sandbox-router (2)
  CRDs: 4

Substrate, namespace ate-system
  ate-api-server (2), ate-controller, ate-idp-server (2), atelet (node agent),
  atenet-egress, atenet-router, k8s-credential-provider, postgres, rustfs
  CRDs: 3
  worker pod: runAsUser 0, capabilities add NET_ADMIN, SYS_ADMIN, ...
```

Full output: [`results/2026-12-09/06-operations.txt`](../../results/2026-12-09/06-operations.txt)

## Run it

```bash
./comparisons/06-operations/run.sh
```

This step only reads from the clusters. Replica counts are what these two installs happened to run, not a recommendation.
