# Hello World with Agent Sandbox

## Run

```bash
./up.sh     # create kind cluster "sandbox-hello", install Agent Sandbox v1.0.13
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

**1. Create a sandbox**
```bash
kubectl -n hello apply -f manifests/20-sandbox.yaml
```
The controller creates pod `hello`, headless Service `hello` and PVC `workspace-hello`.
`status.serviceFQDN` reports `hello.hello.svc.cluster.local`.

**2. Call it**
```bash
kubectl -n hello exec client -- curl -s http://hello.hello.svc.cluster.local:8080/
```
Returns visit #1, #2, #3. The counter is written to the PVC.

**3. Suspend it**
```bash
kubectl -n hello patch sandbox hello --type=merge -p '{"spec":{"operatingMode":"Suspended"}}'
```
The pod is deleted. The Sandbox, Service and PVC stay.

**4. Resume it**
```bash
kubectl -n hello patch sandbox hello --type=merge -p '{"spec":{"operatingMode":"Running"}}'
```
A new pod with the same name, DNS name and PVC. Returns visit #4 with a new boot time:
the disk survived, the process restarted.

**5. Create a warm pool**
```bash
kubectl -n hello apply -f manifests/30-warmpool.yaml
```
`SandboxTemplate` defines the sandbox. `SandboxWarmPool` keeps 2 sandboxes from it running and unused.
The template also creates a NetworkPolicy: only pods labelled `role=client` can connect.

**6. Claim a sandbox**
```bash
kubectl -n hello apply -f manifests/40-claim.yaml
```
`SandboxClaim` takes one running sandbox from the pool (Ready in 0.2s).
The pool starts a new sandbox to get back to 2. A pod without `role=client` cannot connect.

**7. Release the claim**
```bash
kubectl -n hello delete sandboxclaim alice-session
```
The claimed sandbox is deleted. It does not go back to the pool.

## Files

| File | Contents |
|---|---|
| `manifests/00-agent-sandbox-v1.0.13.yaml` | Agent Sandbox install (CRDs + controller) |
| `manifests/10-hello-app.yaml` | The HTTP server code (ConfigMap) |
| `manifests/20-sandbox.yaml` | `Sandbox` |
| `manifests/30-warmpool.yaml` | `SandboxTemplate` + `SandboxWarmPool` |
| `manifests/40-claim.yaml` | `SandboxClaim` |
