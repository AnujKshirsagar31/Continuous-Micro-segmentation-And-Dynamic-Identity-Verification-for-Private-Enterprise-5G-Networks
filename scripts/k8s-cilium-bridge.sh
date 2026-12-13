#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bin="$repo_root/bin"
pdp_port=18190
subject="spiffe://grid.example/edge/gnb-01"

export ZTC_PDP_TOKEN="$(python3 -c 'import secrets; print(secrets.token_hex(32))')"
ZTC_LISTEN="127.0.0.1:$pdp_port" "$bin/ztc-pdp" >/tmp/ztc-pdp-k8s.log 2>&1 &
PDP_PID=$!
trap 'kill "$PDP_PID" 2>/dev/null || true' EXIT

for _ in $(seq 1 50); do curl -fs -o /dev/null "http://127.0.0.1:$pdp_port/healthz" && break; sleep 0.1; done

echo "=== 1. Baseline: gnb-01 authenticates to ztc-pdp (trustScore >= 0.8) ==="
ZTC_PDP_URL="http://127.0.0.1:$pdp_port" "$bin/ztcctl" signal -subject "$subject" -kind authentication -value 1.0
ZTC_PDP_URL="http://127.0.0.1:$pdp_port" "$bin/ztcctl" signal -subject "$subject" -kind posture -value 1.0

kubectl label pod -n private-5g -l app=gnb-01 ztc.trust-status=trusted --overwrite >/dev/null
printf "gNB-01 -> UPF-01 N3 traffic (Cilium eBPF): "
kubectl exec -n private-5g deploy/gnb-01 -- curl -s --max-time 3 http://upf-01:8080 && echo ""

echo "=== 2. Anomaly Detected: Injecting IDS behaviour=0.95 & compromise signals ==="
ZTC_PDP_URL="http://127.0.0.1:$pdp_port" "$bin/ztcctl" signal -subject "$subject" -kind behaviour -value 0.95
ZTC_PDP_URL="http://127.0.0.1:$pdp_port" "$bin/ztcctl" signal -subject "$subject" -kind compromise -value 1.0

SCORE=$(curl -s -H "Authorization: Bearer $ZTC_PDP_TOKEN" "http://127.0.0.1:$pdp_port/v1/subjects" | python3 -c 'import json,sys; d=json.load(sys.stdin); print([s["score"] for s in d.get("subjects",[]) if "gnb-01" in s.get("subject","")][0])' 2>/dev/null || echo "0.0")
echo "Updated ZTC Trust Score for $subject: $SCORE (threshold < 0.30 -> QUARANTINE)"

echo "=== 3. Syncing Quarantine Label to Kubernetes -> Cilium eBPF Drops Traffic ==="
kubectl label pod -n private-5g -l app=gnb-01 ztc.trust-status=quarantined --overwrite
printf "gNB-01 -> UPF-01 N3 traffic after quarantine: "
if kubectl exec -n private-5g deploy/gnb-01 -- curl -s --max-time 3 http://upf-01:8080; then
  echo "UNEXPECTED ALLOW"
else
  echo "BLOCKED AT KERNEL LEVEL (CiliumNetworkPolicy Drop)"
fi
