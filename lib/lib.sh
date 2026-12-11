# Shared helpers. Sourced by every step.
set -euo pipefail
LAB="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$LAB/env.sh"

# Agent Sandbox cluster
ask() { kubectl --kubeconfig "$AS_KUBECONFIG" --context "$AS_CONTEXT" "$@"; }
as_py() { uv run -q --with 'k8s-agent-sandbox==1.0.13' python "$LAB/lib/agent_sandbox.py" "$@"; }

# Substrate cluster
subk() { kubectl --context "$SUB_CONTEXT" "$@"; }
# kubectl-ate wants global flags after the subcommand; drop its identity warning.
ate() { kubectl ate "$@" --context "$SUB_CONTEXT" 2> >(grep -v 'no --token-file given' >&2); }

title() { printf '\n=== %s ===\n\n' "$*"; }
side() { printf '\n--- %s ---\n' "$*"; }
run() { local c="$*"; c="${c/#ate /kubectl ate }"; c="${c/#subk /kubectl }"; c="${c/#ask /kubectl }"; printf '$ %s\n' "$c"; "$@"; }

# Milliseconds since the epoch (portable: macOS date has no %N).
now_ms() { python3 -c 'import time;print(int(time.time()*1000))'; }

# Start `kubectl ate proxy` for an actor on a local port; remembers the pid.
PROXIES=()
proxy() { # actor port
  kubectl ate proxy actor "$1" "$2:80" -a lab --context "$SUB_CONTEXT" >/dev/null 2>&1 &
  PROXIES+=($!); disown $!
  for _ in $(seq 1 50); do nc -z localhost "$2" 2>/dev/null && return 0; sleep 0.2; done
  echo "proxy for $1 on :$2 did not come up" >&2; return 1
}
stop_proxies() { for p in "${PROXIES[@]:-}"; do [ -n "$p" ] && kill "$p" 2>/dev/null || true; done; PROXIES=(); }
trap stop_proxies EXIT

# POST to the probe in an actor through its proxy.
probe() { curl -s -m 30 -X POST "http://localhost:$1$2" ${3:+-H 'Content-Type: application/json' -d "$3"}; }

# "<STATE> <worker pod or <none>>"
actor_state() { ate get actor "$1" -a lab -o json | python3 -c 'import json,sys;s=json.load(sys.stdin).get("status",{});print(s.get("state","?").replace("ACTOR_STATE_",""), (s.get("workerAssignment") or {}).get("workerPod","<none>"))'; }

actor_uid() { ate get actor "$1" -a lab -o json | python3 -c 'import json,sys;print(json.load(sys.stdin)["metadata"]["uid"])'; }

# kind only: the gVisor sandbox process (runsc-sandbox) Substrate runs for an
# actor, found on the node by the actor's UID. Prints "<pid>" or "none".
NODE_CONTAINER="${NODE_CONTAINER:-ate-control-plane}"
runsc_pid() {
  docker exec "$NODE_CONTAINER" sh -c "ps -eo pid,args | grep 'runsc-sandbox .*actors/$1/' | grep -v grep | awk '{print \$1}'" 2>/dev/null | head -1 | grep . || echo none
}
