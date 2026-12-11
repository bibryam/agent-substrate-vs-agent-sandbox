#!/usr/bin/env bash
# Plain kind cluster. Agent Sandbox is NOT installed here.
set -euo pipefail
cd "$(dirname "$0")"
export KUBECONFIG="$PWD/kubeconfig"
CLUSTER=sandbox-manual
kind get clusters | grep -qx "$CLUSTER" || kind create cluster --name "$CLUSTER" --kubeconfig "$KUBECONFIG"
kind export kubeconfig --name "$CLUSTER" --kubeconfig "$KUBECONFIG" >/dev/null
for img in docker.io/library/python:3.12-alpine docker.io/curlimages/curl:8.11.1; do
  docker exec "$CLUSTER-control-plane" crictl pull "$img" >/dev/null
done
kubectl version | tail -1
echo "CRDs with 'agents' in the name: $(kubectl get crd -o name | grep -c agents || true)"
