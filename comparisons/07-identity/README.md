# 07. Identity: the pod's service account vs an identity per actor

**Question:** who is this agent, to the systems it calls? Is the identity per pod or per agent?

| | Kubernetes Agent Sandbox | Agent Substrate |
|---|---|---|
| The identity | The pod's Kubernetes service account | A SPIFFE certificate and signed tokens per actor |
| Granularity | One per template when claimed from a pool; a directly created `Sandbox` can name its own | One per actor, even when actors share a worker pod |
| Who holds the credential | The pod, if you mount the token (off by default for templates) | The worker's tunnel and the egress gateway; the actor's code never sees it |

```
Agent Sandbox                          Agent Substrate
┌─ pod (sandbox A) ─┐                  ┌─ worker pod ───────────────────────────────┐
│ SA: template-sa   │ ← identity       │ SA / pod identity (the worker's own)       │
└───────────────────┘                  │  ┌ actor id1 ┐ ┌ actor id2 ┐ ┌ actor id3 ┐ │
┌─ pod (sandbox B) ─┐                  │  │ spiffe:// │ │ spiffe:// │ │ spiffe:// │ │
│ SA: template-sa   │ ← same identity  │  │ .../lab/  │ │ .../lab/  │ │ .../lab/  │ │
└───────────────────┘                  │  │ id1       │ │ id2       │ │ id3       │ │
                                       │  └───────────┘ └───────────┘ └───────────┘ │
 one identity per service account:     └────────────────────────────────────────────┘
 every sandbox claimed from a template  actor ID: spiffe://<trust domain>/worker-for-actor/<atespace>/<actor>
 shares it; a Sandbox you create
 directly can name its own
```

## What we saw

```
Agent Sandbox: two sandboxes claimed from the same template
  sandbox 1: pod probe-pool-2zmxw  serviceAccountName=default  automountServiceAccountToken=false
  sandbox 2: pod probe-pool-gcs26  serviceAccountName=default  automountServiceAccountToken=false
  token file inside: No such file or directory

Substrate: two actors on the same worker pod, each with an egress rule that asks for an actor JWT
  id1 on lab-68c78fb4cd-f7fdd: httpbin.org received a JWT with
      iss=https://idp.ate-system.svc  sub=actor/lab/id1  aud=['https://httpbin.org']  lifetime=300s
  id2 on lab-68c78fb4cd-f7fdd: httpbin.org received a JWT with
      iss=https://idp.ate-system.svc  sub=actor/lab/id2  aud=['https://httpbin.org']  lifetime=300s
  the actor's own environment: {} {}
```

Full output: [`results/2026-12-11/07-identity.txt`](../../results/2026-12-11/07-identity.txt)

## Run it

```bash
./comparisons/07-identity/run.sh
```

## Read from source, not tested here

Agent Sandbox v1.0.13:

- A `SandboxClaim` has no service account or identity field (`extensions/api/v1beta1/sandboxclaim_types.go`).
- Identity assigned at claim time is planned (`roadmap.md`, "Sandbox / Pod Identity Association").
- The project has no SPIFFE support of its own; its examples use cloud workload identity or a third-party gateway. A sandbox is an ordinary pod, so SPIRE, a service mesh or Kubernetes pod certificates can give it a SPIFFE ID, normally derived from the service account. That route is not tested here.

Agent Substrate v1.0.1:

- The actor certificate is `spiffe://substrate-actor.local/worker-for-actor/<atespace>/<name>`, valid for one hour (`cmd/ateapi/internal/workerservice/certificate.go`).
- Its private key stays in the worker's tunnel process, outside the sandbox (`internal/atunnel/egress/credential.go`).
- Token keys are served at an OIDC discovery endpoint (`cmd/ate-idp-server/internal/server/server.go`; `docs/guides/actor-jwt-federation.md`).
- The router does not tell an actor who called it, and built-in actor-to-actor authorization "will be added in the future" (`docs/security/security.md`).

The step sends the token to `httpbin.org`, which echoes it back; nothing verifies the signature.
