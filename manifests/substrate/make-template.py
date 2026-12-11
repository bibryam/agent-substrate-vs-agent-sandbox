"""Print an ActorTemplate (JSON) that runs the probe image.

usage: make-template.py NAME FIDELITY IMAGE   FIDELITY = MEMORY | VOLUMES
                                             IMAGE pinned by digest (Substrate requires it)
"""
import json
import sys

name, fidelity, image = sys.argv[1], sys.argv[2], sys.argv[3]

print(json.dumps({
    "metadata": {"atespace": "lab", "name": name},
    "workerSelector": {"matchLabels": {"workload": "lab"}},
    "containers": [{
        "name": "probe",
        "image": image,
        "env": [
            {"name": "DATA_DIR", "value": "/data"},
            # Trust the egress gateway, which terminates TLS for https rules.
            {"name": "SSL_CERT_FILE", "value": "/run/ate/egress-trust-bundle/trust-bundle.pem"},
        ],
        "volumeMounts": [
            {"name": "data", "mountPath": "/data"},
            {"name": "system-info", "mountPath": "/run/ate"},
        ],
        "wakeupProbe": {"httpGet": {"path": "/readyz", "port": 80}},
    }],
    "resources": {"limits": {"cpuMillicores": 250, "memoryBytes": 268435456}},
    "snapshotConfig": {"preferredFidelity": f"SNAPSHOT_FIDELITY_{fidelity}"},
    "volumes": [
        {"name": "data", "durableDir": {}},
        {"name": "system-info", "systemInfo": {"dataSources": [{"trustBundle": {
            "names": ["egress-mitm.ate.dev", "system-roots.ate.dev"],
            "path": "egress-trust-bundle/trust-bundle.pem"}}]}},
    ],
}, indent=2))
