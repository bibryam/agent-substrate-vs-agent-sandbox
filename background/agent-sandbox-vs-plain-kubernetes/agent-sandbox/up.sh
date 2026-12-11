#!/usr/bin/env bash
# Create a throwaway kind cluster and install Agent Sandbox v1.0.13 (core + extensions).
# Uses its own kubeconfig file, so your current kubectl context is never touched.
set -euo pipefail
cd "$(dirname "$0")"
export KUBECONFIG="$PWD/kubeconfig"
CLUSTER=sandbox-hello

kind get clusters | grep -qx "$CLUSTER" || kind create cluster --name "$CLUSTER" --kubeconfig "$KUBECONFIG"
kind export kubeconfig --name "$CLUSTER" --kubeconfig "$KUBECONFIG" >/dev/null

# Pre-pull the images on the node so demo timings are not image-pull timings.
for img in docker.io/library/python:3.12-alpine docker.io/curlimages/curl:8.11.1; do
  docker exec "$CLUSTER-control-plane" crictl pull "$img" >/dev/null
done

kubectl apply --server-side -f manifests/00-agent-sandbox-v1.0.13.yaml >/dev/null
kubectl -n agent-sandbox-system rollout status deploy/agent-sandbox-controller --timeout=180s
kubectl get crd | grep agents.x-k8s.io
