#!/usr/bin/env bash
# What stands between the agent's code and the node?
source "$(dirname "$0")/../../lib/lib.sh"

title "2. Isolation boundary: opt-in RuntimeClass vs always gVisor or microVM"

side "Agent Sandbox: the lab template sets no runtimeClassName (the project default)"
echo "RuntimeClasses on this cluster: $(ask get runtimeclass --no-headers 2>/dev/null | awk '{print $1}' | tr '\n' ' ')"
as_py isolation
echo "node kernel:              $(ask get nodes -o jsonpath='{.items[0].status.nodeInfo.kernelVersion}')"

side "Substrate: the class comes from the WorkerPool; the template cannot turn it off"
run subk get workerpool lab -n lab -o jsonpath='{.spec.sandboxClasses}'; echo
ate create actor i1 -a lab --template probe-memory >/dev/null
proxy i1 18201
echo "kernel seen by the code inside: $(curl -s localhost:18201/whoami | python3 -c 'import json,sys;print(json.load(sys.stdin)["kernel"])')"
echo "node kernel:                    $(subk get nodes -o jsonpath='{.items[0].status.nodeInfo.kernelVersion}')"
echo "sandbox class in the actor record: $(ate get actor i1 -a lab -o json | python3 -c 'import json,sys;print(json.load(sys.stdin)["status"]["workerAssignment"]["sandboxRuntime"]["sandboxClass"])')"

stop_proxies
ate delete actor i1 -a lab >/dev/null
