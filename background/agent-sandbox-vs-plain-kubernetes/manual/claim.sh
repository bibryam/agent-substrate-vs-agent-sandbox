#!/usr/bin/env bash
# Replaces: SandboxClaim. Usage: ./claim.sh <claim-name>
# 1) pick a Ready idle pod  2) relabel it with an optimistic lock (resourceVersion),
#    so two concurrent claims cannot take the same pod  3) give it a Service named
#    after the pod, owned by the pod, so deleting the pod cleans up the Service.
set -euo pipefail
NAME=$1; NS=hello
for attempt in 1 2 3 4 5; do
  POD=$(kubectl -n $NS get pod -l pool=hello-pool,state=idle \
        -o jsonpath='{range .items[*]}{.metadata.name} {.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' \
        | awk '$2=="True"{print $1; exit}')
  [ -n "$POD" ] || { sleep 1; continue; }
  RV=$(kubectl -n $NS get pod "$POD" -o jsonpath='{.metadata.resourceVersion}')
  if kubectl -n $NS label pod "$POD" state=claimed claim="$NAME" --overwrite --resource-version="$RV" >/dev/null 2>&1; then
    UID_=$(kubectl -n $NS get pod "$POD" -o jsonpath='{.metadata.uid}')
    kubectl apply -f - >/dev/null <<YAML
apiVersion: v1
kind: Service
metadata:
  name: $POD
  namespace: $NS
  labels: {claim: $NAME}
  ownerReferences: [{apiVersion: v1, kind: Pod, name: $POD, uid: $UID_}]
spec:
  clusterIP: None
  selector: {claim: $NAME}
  ports: [{port: 8080}]
YAML
    echo "$POD"; exit 0
  fi
done
echo "no idle pod available" >&2; exit 1
