#!/usr/bin/env python3
import json
import os
import subprocess
import time
import urllib.parse
import urllib.request

PDP_URL = os.environ.get("ZTC_PDP_URL", "http://127.0.0.1:18190")
NAMESPACE = os.environ.get("ZTC_NAMESPACE", "private-5g")
THRESHOLD = float(os.environ.get("ZTC_TRUST_THRESHOLD", "0.30"))

SUBJECT_TO_POD_APP = {
    "spiffe://grid.example/edge/gnb-01": "gnb-01",
    "spiffe://grid.example/fog/upf-01": "upf-01",
}

last_status = {}

def fetch_score(spiffe_id):
    query = urllib.parse.urlencode({"subject": spiffe_id})
    with urllib.request.urlopen(f"{PDP_URL}/v1/trust?{query}", timeout=2) as resp:
        data = json.loads(resp.read().decode())
        return float(data.get("score", 0.0)), data.get("level", "untrusted")

def sync_pod_label(app_label, status, score, level):
    if last_status.get(app_label) == status:
        return
    subprocess.run(
        [
            "kubectl", "label", "pod", "-n", NAMESPACE,
            "-l", f"app={app_label}",
            f"ztc.trust-status={status}", "--overwrite",
        ],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    last_status[app_label] = status
    print(f"[RECONCILER] {app_label} (score={score:.2f}, level={level}) -> ztc.trust-status={status}", flush=True)

print(f"[RECONCILER] Watching {PDP_URL}/v1/trust (threshold={THRESHOLD})...", flush=True)
while True:
    for spiffe_id, app_label in SUBJECT_TO_POD_APP.items():
        try:
            score, level = fetch_score(spiffe_id)
            desired = "trusted" if score >= THRESHOLD else "quarantined"
            sync_pod_label(app_label, desired, score, level)
        except Exception as exc:
            print(f"[RECONCILER] Poll warning ({app_label}): {exc}", flush=True)
    time.sleep(2)
