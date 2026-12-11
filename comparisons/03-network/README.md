# 03. Network: both restrict egress, only one keeps the secret out

**Question:** the agent needs `api.github.com` and a GitHub token. What can it reach, and can it read the token?

| | Kubernetes Agent Sandbox | Agent Substrate |
|---|---|---|
| Default egress | Public internet allowed; private ranges and metadata blocked | Everything denied until the actor has a policy |
| Rule granularity | IP ranges, one policy per template | Hostnames, one policy per actor |
| Where the token lives | In the sandbox, as an env var from a Secret | Outside; the egress gateway adds it to the request |

## What we saw

```
Agent Sandbox
  egress to api.github.com            -> 200
  egress to any other site (pypi.org) -> 200
  egress to cluster API (10.96.0.1)   -> timed out
  secret: env inside the sandbox      -> {"GITHUB_TOKEN": "ghp_LAB_FAKE_TOKEN_1234567890"}

Substrate (one rule: api.github.com and httpbin.org, with a credential)
  egress to api.github.com            -> 200
  egress to any other site (pypi.org) -> Name or service not known
  egress to cluster API (10.96.0.1)   -> connection closed
  secret: env inside the actor        -> {}
  the agent sent "Bearer placeholder"; httpbin.org received "Bearer ghp_LAB_FAKE_TOKEN_1234567890"
```

Full output: [`results/2026-12-09/03-network.txt`](../../results/2026-12-09/03-network.txt)

## Run it

```bash
./comparisons/03-network/run.sh
```

The token is a made-up string. The step calls `api.github.com`, `pypi.org` and `httpbin.org` from inside the sandboxes; set `ECHO_URL` and `ECHO_HOST` in `env.sh` to use another echo service.
