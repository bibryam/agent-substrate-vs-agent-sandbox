#!/usr/bin/env bash
# Agent Sandbox "Hello World", end to end. Re-runnable: it resets the "hello" namespace.
set -euo pipefail
cd "$(dirname "$0")"
export KUBECONFIG="$PWD/kubeconfig"
k() { kubectl -n hello "$@"; }
step() { printf '\n\033[1m=== %s\033[0m\n' "$*"; }
run()  { printf '$ %s\n' "$*"; eval "$@"; }
hit()  { k exec "${2:-client}" -- curl -s --max-time 3 "http://$1:8080/" 2>/dev/null || echo "(blocked: no response from $1 within 3s)"; }

step "0. Fresh namespace + a client pod to call sandboxes from inside the cluster"
kubectl delete ns hello --ignore-not-found --wait >/dev/null
kubectl create ns hello >/dev/null
k apply -f manifests/10-hello-app.yaml >/dev/null
k run client --labels=role=client --image=curlimages/curl:8.11.1 --command -- sleep infinity >/dev/null
k run stranger --image=curlimages/curl:8.11.1 --command -- sleep infinity >/dev/null
k wait --for=condition=Ready pod/client pod/stranger --timeout=60s >/dev/null

step "1. Create ONE Sandbox (core CRD). The controller makes a pod, a headless Service and a PVC"
run k apply -f manifests/20-sandbox.yaml
run k wait --for=condition=Ready sandbox/hello --timeout=120s
run k get sandbox,pod,svc,pvc -l '!run'
echo; echo "status.serviceFQDN = $(k get sandbox hello -o jsonpath='{.status.serviceFQDN}')"

step "2. Call it by its stable DNS name"
FQDN=$(k get sandbox hello -o jsonpath='{.status.serviceFQDN}')
hit "$FQDN"; hit "$FQDN"; hit "$FQDN"

step "3. Suspend it: pod goes away, Sandbox object + PVC stay"
run "k patch sandbox hello --type=merge -p '{\"spec\":{\"operatingMode\":\"Suspended\"}}'"
run k wait --for=condition=Suspended sandbox/hello --timeout=60s
run k get sandbox,pod,svc,pvc -l '!run'

step "4. Resume it: new pod, same name, same DNS, same disk -> counter continues, process is fresh"
run "k patch sandbox hello --type=merge -p '{\"spec\":{\"operatingMode\":\"Running\"}}'"
run k wait --for=condition=Ready sandbox/hello --timeout=120s
hit "$FQDN"

step "5. Warm pool: template + 2 pre-warmed sandboxes waiting for users"
run k apply -f manifests/30-warmpool.yaml
for i in $(seq 1 60); do
  [ "$(k get sandboxwarmpool hello-pool -o jsonpath='{.status.readyReplicas}' 2>/dev/null)" = "2" ] && break; sleep 1
done
run k get sandboxtemplate,sandboxwarmpool,sandbox

step "6. A user claims a sandbox: adopted from the pool, Ready almost instantly"
T0=$(python3 -c 'import time;print(time.time())')
k apply -f manifests/40-claim.yaml
k wait --for=condition=Ready sandboxclaim/alice-session --timeout=60s >/dev/null
T1=$(python3 -c 'import time;print(time.time())')
printf 'claim -> Ready in %.1fs\n' "$(python3 -c "print($T1-$T0)")"
CLAIMED=$(k get sandboxclaim alice-session -o jsonpath='{.status.sandbox.name}')
CFQDN=$(k get sandboxclaim alice-session -o jsonpath='{.status.sandbox.serviceFQDN}')
echo "claimed sandbox: $CLAIMED  ($CFQDN)"
hit "$CFQDN"

step "6b. Template sandboxes get a NetworkPolicy: the same call from an unlabelled pod is dropped"
hit "$CFQDN" stranger
run k get networkpolicy
sleep 3
run k get sandboxclaim,sandbox
echo "(the pool already re-filled itself back to 2 unclaimed sandboxes)"

step "7. Release the claim"
run k delete sandboxclaim alice-session --wait
run k get sandbox

printf '\n\033[1mDone.\033[0m Clean up with ./down.sh\n'
