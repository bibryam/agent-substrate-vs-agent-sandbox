#!/usr/bin/env bash
# What do you hold after "create", and what does an idle one cost?
source "$(dirname "$0")/../../lib/lib.sh"

title "1. Unit and density: a whole pod vs a slot on a shared worker"

side "Agent Sandbox: claim three sandboxes from the warm pool"
as_py unit

side "Substrate: create four actors"
for a in u1 u2 u3 u4; do ate create actor "$a" -a lab --template probe-memory >/dev/null; done
run ate get actor -a lab
echo
echo '$ kubectl get actors -n lab   (actors are not Kubernetes objects)'
subk get actors -n lab 2>&1 | head -2 || true
echo
run subk get pods -n lab
echo
echo "Wake each actor with one request:"
port=18100
for a in u1 u2 u3 u4; do
  port=$((port + 1)); proxy "$a" "$port"
  t=$(now_ms); out=$(probe "$port" /count); dt=$(( $(now_ms) - t ))
  echo "  $a: first request ${dt} ms -> $out"
done
echo
run ate get actor -a lab
echo
echo "Worker pods in namespace lab: $(subk get pods -n lab --no-headers | wc -l | tr -d ' ')"
echo "Running actors on them:       $(ate get actor -a lab | grep -c RUNNING)"
echo
if command -v docker >/dev/null && docker inspect "$NODE_CONTAINER" >/dev/null 2>&1; then
  echo "On the node, one gVisor sandbox process per actor (kind only):"
  for a in u1 u2 u3 u4; do echo "  $a -> runsc-sandbox pid $(runsc_pid "$(actor_uid "$a")")"; done
fi

stop_proxies
for a in u1 u2 u3 u4; do ate delete actor "$a" -a lab >/dev/null; done
