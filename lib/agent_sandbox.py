"""Agent Sandbox side of the lab, through the project's Python SDK.

usage: lab.py STEP [args]     (run through ../lib.sh, which sets the cluster)
"""
import json
import os
import pathlib
import statistics
import subprocess
import sys
import time

from kubernetes import config
from k8s_agent_sandbox import SandboxClient

NS = "lab"
POOL = "probe-pool"
PROBE = (pathlib.Path(__file__).resolve().parents[1] / "probe" / "probe.py").read_text()
KUBECTL = ["kubectl", "--kubeconfig", os.environ["AS_KUBECONFIG"], "--context", os.environ["AS_CONTEXT"], "-n", NS]


def client():
    api = config.new_client_from_config(config_file=os.environ["AS_KUBECONFIG"], context=os.environ["AS_CONTEXT"])
    return SandboxClient(api_client=api)


def kubectl(*args):
    return subprocess.run(KUBECTL + list(args), capture_output=True, text=True).stdout.strip()


def sh(sb, cmd):
    r = sb.commands.run(cmd)
    return r.stdout.strip() or r.stderr.strip()


def new(c):
    t = time.perf_counter()
    sb = c.create_sandbox(warmpool=POOL, namespace=NS)
    dt = time.perf_counter() - t
    sb.files.write("probe.py", PROBE)
    return sb, dt


def pod_of(sb):
    return kubectl("get", "pod", "-l", f"agents.x-k8s.io/sandbox-name-hash={sb.get_sandbox_name_hash()}",
                   "-o", "jsonpath={.items[0].metadata.name} {.items[0].metadata.uid}")


def ms(s):
    return f"{s * 1000:.0f} ms"


def step_unit():
    c = client()
    sbs = []
    for i in range(3):
        sb, dt = new(c)
        sbs.append(sb)
        print(f"sandbox {i + 1}: create_sandbox took {ms(dt)} (warm pool)")
    print()
    print("$ kubectl get sandboxclaim,sandbox,pod -n lab")
    print(kubectl("get", "sandboxclaim,sandbox,pod", "-o", "wide"))
    print()
    for sb in sbs:
        print(f"claimed sandbox -> its own pod: {pod_of(sb).split()[0]}  hostname inside: {sh(sb, 'hostname')}")
    for sb in sbs:
        sb.terminate()


def step_network():
    c = client()
    sb, _ = new(c)
    for label, url in [("api.github.com", "https://api.github.com"),
                       ("any other site (pypi.org)", "https://pypi.org"),
                       ("cluster API (10.96.0.1)", "https://10.96.0.1")]:
        out = json.loads(sh(sb, f"python3 probe.py fetch {url}"))
        print(f"  egress to {label:28s} -> {out.get('status') or out.get('error')}")
    print("  secret: env inside the sandbox ->", sh(sb, "python3 probe.py env GITHUB"))
    sb.terminate()


def step_isolation():
    c = client()
    sb, _ = new(c)
    pod = pod_of(sb).split()[0]
    print(f"pod {pod}: runtimeClassName = '{kubectl('get', 'pod', pod, '-o', 'jsonpath={.spec.runtimeClassName}')}'")
    print("kernel seen by the code inside:", sh(sb, "cat /proc/version"))
    sb.terminate()


def step_lifecycle(runs):
    c = client()
    sb, _ = new(c)
    count = "python3 /data/probe.py call 9999 /count"
    # Keep a copy of the probe on the PVC so it can be restarted after resume.
    sh(sb, "cp probe.py /data/probe.py")
    sh(sb, "nohup python3 /data/probe.py serve 9999 >/dev/null 2>&1 &")
    time.sleep(1)
    sh(sb, count); sh(sb, count)
    print("before:", sh(sb, count))
    sus, res, first = [], [], []
    for i in range(runs):
        uid_before = pod_of(sb).split()[1]
        t = time.perf_counter(); sb.suspend(); sus.append(time.perf_counter() - t)
        pods_while_suspended = kubectl("get", "pod", "-l", f"agents.x-k8s.io/sandbox-name-hash={sb.get_sandbox_name_hash()}", "-o", "name") or "<none>"
        pvc_while_suspended = kubectl("get", "pvc", "-o", "jsonpath={.items[*].status.phase}")
        t = time.perf_counter(); sb.resume(); res.append(time.perf_counter() - t)
        t = time.perf_counter(); alive = sh(sb, count); first.append(time.perf_counter() - t)
        if i == 0:
            print(f"while suspended: pods for this sandbox={pods_while_suspended}  PVCs in lab={pvc_while_suspended}")
            print(f"after resume: same pod? {pod_of(sb).split()[1] == uid_before}")
            print(f"after resume, the old process: {alive}")
            print(f"after resume, probe.py written to the container filesystem: {sh(sb, 'ls probe.py 2>&1')}")
        sh(sb, "nohup python3 /data/probe.py serve 9999 >/dev/null 2>&1 &")
        time.sleep(1)
        out = sh(sb, count)
        if i == 0:
            print("after restarting the process from the PVC:", out)
    print("last:", out)
    med = lambda xs: ms(statistics.median(xs))
    print()
    print(f"runs={runs}  median suspend (until Suspended)={med(sus)}  median resume (until Ready)={med(res)}")
    print(f"raw suspend ms: {[round(x * 1000) for x in sus]}")
    print(f"raw resume ms:  {[round(x * 1000) for x in res]}")
    sb.terminate()


def step_interface():
    c = client()
    t = time.perf_counter()
    sb = c.create_sandbox(warmpool=POOL, namespace=NS)
    sb.files.write("hello.py", 'print("hello world")\n')
    r = sb.commands.run("python3 hello.py")
    print(f"stdout={r.stdout!r} exit={r.exit_code}  (claim + write + run: {ms(time.perf_counter() - t)})")
    sb.terminate()


def step_identity():
    c = client()
    sbs = [new(c)[0] for _ in range(2)]
    for i, sb in enumerate(sbs):
        pod = pod_of(sb).split()[0]
        sa = kubectl("get", "pod", pod, "-o", "jsonpath={.spec.serviceAccountName}")
        automount = kubectl("get", "pod", pod, "-o", "jsonpath={.spec.automountServiceAccountToken}")
        token = sh(sb, "ls /var/run/secrets/kubernetes.io/serviceaccount/token 2>&1")
        print(f"sandbox {i + 1}: pod {pod}  serviceAccountName={sa}  automountServiceAccountToken={automount}")
        print(f"           token file inside: {token}")
    for sb in sbs:
        sb.terminate()


if __name__ == "__main__":
    step = sys.argv[1]
    if step == "lifecycle":
        step_lifecycle(int(sys.argv[2]))
    else:
        globals()[f"step_{step}"]()
