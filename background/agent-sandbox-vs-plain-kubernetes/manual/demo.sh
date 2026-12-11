#!/usr/bin/env bash
# The Agent Sandbox "Hello World", rebuilt with plain Kubernetes + kubectl.
# Same steps, same app, same checks as ../agent-sandbox/demo.sh. Re-runnable.
set -euo pipefail
cd "$(dirname "$0")"
export KUBECONFIG="$PWD/kubeconfig"
k() { kubectl -n hello "$@"; }
step() { printf '\n\033[1m=== %s\033[0m\n' "$*"; }
run()  { printf '$ %s\n' "$*"; eval "$@"; }
hit()  { k exec "${2:-client}" -- curl -s --max-time 3 "http://$1:8080/" 2>/dev/null || echo "(blocked: no response from $1 within 3s)"; }
SHOW='app=hello'

step "0. Fresh namespace + a client pod and a stranger pod"
kubectl delete ns hello --ignore-not-found --wait >/dev/null
kubectl create ns hello >/dev/null
k apply -f manifests/10-hello-app.yaml >/dev/null
k run client --labels=role=client --image=curlimages/curl:8.11.1 --command -- sleep infinity >/dev/null
k run stranger --image=curlimages/curl:8.11.1 --command -- sleep infinity >/dev/null
k wait --for=condition=Ready pod/client pod/stranger --timeout=60s >/dev/null

step "1. Sandbox -> StatefulSet(replicas: 1) + headless Service + PVC template"
run k apply -f manifests/20-sandbox.yaml
run k rollout status statefulset/hello --timeout=120s
run k get statefulset,pod,svc,pvc -l "$SHOW"
run k get pvc
FQDN=hello.hello.svc.cluster.local
echo; echo "FQDN (we know it by convention; there is no status field) = $FQDN"

step "2. Call it by its stable DNS name"
hit $FQDN; hit $FQDN; hit $FQDN

step "3. Suspend -> scale to 0: pod goes, StatefulSet + Service + PVC stay"
run k scale statefulset/hello --replicas=0
run k wait --for=delete pod/hello-0 --timeout=60s
run k get statefulset,pod -l "$SHOW"
run k get pvc

step "4. Resume -> scale to 1: new pod, same name, same DNS, same disk"
run k scale statefulset/hello --replicas=1
run k rollout status statefulset/hello --timeout=120s
hit $FQDN

step "5. WarmPool -> ReplicaSet of 2 idle pods (+ NetworkPolicies)"
run k apply -f manifests/30-warmpool.yaml
sleep 1; run k wait --for=condition=Ready pod -l pool=hello-pool,state=idle --timeout=60s
run k get pod -l pool=hello-pool -L state,claim

step "6. SandboxClaim -> ./claim.sh: relabel an idle pod (RS lets go of it and refills)"
T0=$(python3 -c 'import time;print(time.time())')
POD=$(./claim.sh alice-session)
T1=$(python3 -c 'import time;print(time.time())')
printf 'claim -> usable in %.1fs\n' "$(python3 -c "print($T1-$T0)")"
CFQDN=$POD.hello.svc.cluster.local
echo "claimed pod: $POD  ($CFQDN)"
hit $CFQDN
echo "owner of $POD now: '$(k get pod $POD -o jsonpath='{.metadata.ownerReferences[*].kind}')' (empty = released by the ReplicaSet)"

step "6b. NetworkPolicy: same call from an unlabelled pod is dropped; idle pods are unreachable"
hit $CFQDN stranger
IDLE_IP=$(k get pod -l pool=hello-pool,state=idle -o jsonpath='{.items[0].status.podIP}')
hit $IDLE_IP
sleep 2
run k get pod -l pool=hello-pool -L state,claim
echo "(the ReplicaSet already re-filled itself back to 2 idle pods)"

step "7. Release the claim -> delete the pod (its Service is garbage-collected with it)"
run k delete pod $POD --wait
sleep 2
run k get pod,svc -l pool=hello-pool -L state,claim
run k get svc

printf '\n\033[1mDone.\033[0m Clean up with ./down.sh\n'
