#!/usr/bin/env bash
# What runs on each cluster before any agent exists?
source "$(dirname "$0")/../../lib/lib.sh"

title "6. Operating it: what each install runs"

side "Agent Sandbox"
run ask get pods -n agent-sandbox-system
echo "CRDs: $(ask get crd -o name | grep -c agents.x-k8s.io)"

side "Substrate"
run subk get pods -n ate-system
echo "CRDs: $(subk get crd -o name | grep -c ate.dev)"
echo "Worker pod security context (lab pool):"
subk get pods -n lab -o jsonpath='{.items[0].spec.containers[0].securityContext}'; echo
