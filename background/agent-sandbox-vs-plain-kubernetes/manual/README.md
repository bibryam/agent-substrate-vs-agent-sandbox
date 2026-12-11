# Hello World without Agent Sandbox

The same 7 steps as [`../agent-sandbox`](../agent-sandbox/README.md), using only built-in
Kubernetes resources and kubectl. Agent Sandbox is not installed on this cluster.

## Run

```bash
./up.sh     # create kind cluster "sandbox-manual"
./demo.sh   # run steps 1-7 below (re-runnable)
./down.sh   # delete the cluster
```

Expected output: [`demo-output.txt`](demo-output.txt). To run commands by hand: `export KUBECONFIG=$PWD/kubeconfig`.

## Steps

**0. Set up**
```bash
kubectl create namespace hello
kubectl -n hello apply -f manifests/10-hello-app.yaml
kubectl -n hello run client --labels=role=client --image=curlimages/curl:8.11.1 --command -- sleep infinity
```
Creates the namespace, the app code (ConfigMap) and a `client` pod to send requests from.

**1. Create a "sandbox"**
```bash
kubectl -n hello apply -f manifests/20-sandbox.yaml
```
A StatefulSet with 1 replica creates pod `hello-0` and PVC `workspace-hello-0`.
A headless Service gives it the DNS name `hello.hello.svc.cluster.local`.

**2. Call it**
```bash
kubectl -n hello exec client -- curl -s http://hello.hello.svc.cluster.local:8080/
```
Returns visit #1, #2, #3. The counter is written to the PVC.

**3. Suspend it**
```bash
kubectl -n hello scale statefulset/hello --replicas=0
```
The pod is deleted. The StatefulSet, Service and PVC stay.

**4. Resume it**
```bash
kubectl -n hello scale statefulset/hello --replicas=1
```
A new pod with the same name, DNS name and PVC. Returns visit #4 with a new boot time.

**5. Create a warm pool**
```bash
kubectl -n hello apply -f manifests/30-warmpool.yaml
```
A ReplicaSet keeps 2 pods labelled `state=idle` running.
Two NetworkPolicies block all traffic to pool pods, except from `role=client` pods to claimed pods.

**6. Claim a pod**
```bash
./claim.sh alice-session
```
Relabels one idle pod to `state=claimed` (0.2s). It no longer matches the ReplicaSet,
so the ReplicaSet lets go of it and starts a new idle pod. The script then creates a Service
named after the pod. A pod without `role=client` cannot connect.

**7. Release the claim**
```bash
kubectl -n hello delete pod <claimed-pod>
```
The pod is deleted and its Service is deleted with it. The pool stays at 2.

## What Agent Sandbox does that this version does not

- The claim is a script, not a Kubernetes object: nothing retries it, and you cannot list, watch or secure it.
- No expiry: no `shutdownTime` or claim TTL.
- Pool pods cannot have a PVC each, and a claimed pod cannot be suspended.
- Changing the ReplicaSet template does not replace idle pods.
- Security defaults (metadata server block, public-only DNS, router-only access) must be written by hand.
- No sandbox router and no SDK.

## Files

| File | Contents |
|---|---|
| `manifests/10-hello-app.yaml` | The HTTP server code (ConfigMap) |
| `manifests/20-sandbox.yaml` | Headless `Service` + `StatefulSet` |
| `manifests/30-warmpool.yaml` | `ReplicaSet` + 2 `NetworkPolicy` |
| `claim.sh` | Claims an idle pod |
