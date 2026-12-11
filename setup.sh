#!/usr/bin/env bash
# Creates the lab's own resources on both clusters. Installs nothing.
# Idempotent: safe to run again.
source "$(dirname "$0")/lib/lib.sh"

title "Agent Sandbox: namespace lab, template probe, warm pool probe-pool (2), Secret github"
ask apply -f "$LAB/manifests/agent-sandbox/lab.yaml"
ask -n lab wait --for=jsonpath='{.status.readyReplicas}'=2 sandboxwarmpool/probe-pool --timeout=300s

title "Substrate: atespace lab, one worker pool, two templates, Secret github"
WORKER_IMAGE="$(subk get workerpool -A -o jsonpath='{.items[0].spec.workerImage}')"
export WORKER_IMAGE
envsubst '${WORKER_IMAGE}' < "$LAB/manifests/substrate/pool.yaml" | subk apply -f -
subk -n lab rollout status deployment -l workload=lab --timeout=300s 2>/dev/null \
  || subk -n lab wait --for=condition=Ready pod -l workload=lab --timeout=300s

# The probe image: probe.py on python:3.12-slim, pushed to the registry the
# Substrate cluster pulls from. Substrate requires templates to pin a digest.
PROBE_REPO="${PROBE_REPO:-localhost:5001/lab-probe}"
docker build -q -t "$PROBE_REPO:1" "$LAB/probe" >/dev/null
docker push -q "$PROBE_REPO:1" >/dev/null
PROBE_IMAGE="$(docker inspect --format '{{index .RepoDigests 0}}' "$PROBE_REPO:1")"
echo "probe image: $PROBE_IMAGE"

ate get atespace lab >/dev/null 2>&1 || ate create atespace lab
for t in probe-memory:MEMORY probe-volumes:VOLUMES; do
  name="${t%%:*}"; fidelity="${t##*:}"
  current="$(ate get actor-template "$name" -a lab -o json 2>/dev/null | python3 -c 'import json,sys;print(json.load(sys.stdin)["containers"][0]["image"])' 2>/dev/null || true)"
  if [ -n "$current" ] && [ "$current" != "$PROBE_IMAGE" ]; then
    echo "template $name has an older probe image; recreating it"
    ate delete actor-template "$name" -a lab >/dev/null
    current=""
  fi
  if [ -z "$current" ]; then
    python3 "$LAB/manifests/substrate/make-template.py" "$name" "$fidelity" "$PROBE_IMAGE" | ate create actor-template -f -
  fi
done

# Let atespace "lab" resolve Secrets in namespace lab-secrets (credential step).
# Adds one entry to the provider's policy and keeps any existing ones.
subk -n ate-system get configmap k8s-credential-provider-namespace-policy -o jsonpath='{.data.namespace-policy\.yaml}' \
| uv run -q --with pyyaml python -c '
import sys, yaml, json
p = yaml.safe_load(sys.stdin) or {}
pol = p.get("policies") or []
if not any(x.get("atespace") == "lab" for x in pol):
    pol.append({"atespace": "lab", "allowedNamespaces": ["lab-secrets"]})
p["policies"] = pol
print(json.dumps({"data": {"namespace-policy.yaml": yaml.safe_dump(p)}}))
' > /tmp/lab-cm-patch.json
subk -n ate-system patch configmap k8s-credential-provider-namespace-policy --type merge --patch-file /tmp/lab-cm-patch.json
rm -f /tmp/lab-cm-patch.json

title "Ready"
ate get actor-template -a lab
