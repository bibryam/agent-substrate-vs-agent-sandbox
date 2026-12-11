#!/usr/bin/env bash
# The agent pauses for a human. What survives, how long do pause and wake take,
# and what happens to the pod or process?
source "$(dirname "$0")/../../lib/lib.sh"

median() { python3 -c 'import sys,statistics;x=[int(v) for v in sys.argv[1:]];print(int(statistics.median(x)))' "$@"; }

title "4. Lifecycle: suspend deletes the pod vs suspend checkpoints the process (runs=$RUNS)"

side "Agent Sandbox: counters in a background process, a PVC at /data, and /tmp"
as_py lifecycle "$RUNS"

substrate_cycle() { # actor template port
  local a="$1" tpl="$2" port="$3"
  side "Substrate: template $tpl"
  ate create actor "$a" -a lab --template "$tpl" >/dev/null
  proxy "$a" "$port"
  probe "$port" /count >/dev/null; probe "$port" /count >/dev/null
  echo "before:  $(probe "$port" /count)"
  local sus=() wake=() get=()
  for i in $(seq 1 "$RUNS"); do
    local pid_before; pid_before=$(runsc_pid "$(actor_uid "$a")")
    t=$(now_ms); ate get actor "$a" -a lab >/dev/null; get+=($(( $(now_ms) - t )))
    t=$(now_ms); ate suspend actor "$a" -a lab >/dev/null; sus+=($(( $(now_ms) - t )))
    local state_s pid_s; state_s=$(actor_state "$a"); pid_s=$(runsc_pid "$(actor_uid "$a")")
    t=$(now_ms); out=$(probe "$port" /count); wake+=($(( $(now_ms) - t )))
    if [ "$i" = 1 ]; then
      echo "while suspended: actor=$state_s  gVisor process=$pid_s (was $pid_before)  worker pods in lab=$(subk get pods -n lab --no-headers | wc -l | tr -d ' ')"
      echo "after the next request (nobody called resume): $(actor_state "$a")  gVisor process=$(runsc_pid "$(actor_uid "$a")")"
      echo "after:   $out"
    fi
  done
  echo "last:    $out"
  echo
  echo "runs=$RUNS  median suspend (CLI call)=$(median "${sus[@]}") ms  median wake (first request after suspend)=$(median "${wake[@]}") ms"
  echo "         median 'kubectl ate get actor' (CLI overhead baseline)=$(median "${get[@]}") ms"
  echo "raw suspend ms: ${sus[*]}"
  echo "raw wake ms:    ${wake[*]}"
  stop_proxies
  ate delete actor "$a" -a lab >/dev/null
}

substrate_cycle l-mem probe-memory 18501
substrate_cycle l-vol probe-volumes 18502
