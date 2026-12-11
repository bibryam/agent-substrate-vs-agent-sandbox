#!/usr/bin/env bash
# Removes what setup.sh created. Leaves both installs alone.
source "$(dirname "$0")/lib/lib.sh"
for a in $(ate get actor -a lab -o json 2>/dev/null | python3 -c 'import json,sys
d=json.load(sys.stdin); d=d if isinstance(d,list) else d.get("actors",[d])
print(" ".join(x["metadata"]["name"] for x in d if "metadata" in x))' 2>/dev/null); do
  ate delete actor "$a" -a lab >/dev/null || true
done
for t in probe-memory probe-volumes; do ate delete actor-template "$t" -a lab >/dev/null 2>&1 || true; done
ate delete atespace lab >/dev/null 2>&1 || true
subk delete workerpool lab -n lab --ignore-not-found
subk delete ns lab lab-secrets --ignore-not-found
echo "Note: the 'lab' entry in k8s-credential-provider-namespace-policy is left in place; remove it by hand if you want."
ask delete ns lab --ignore-not-found
