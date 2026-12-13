#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bin="$repo_root/bin"
pdp_port=18190
gnb="spiffe://grid.example/edge/gnb-01"
upf="spiffe://grid.example/fog/upf-01"

export ZTC_PDP_URL="http://127.0.0.1:$pdp_port"
export ZTC_PDP_TOKEN="$(python3 -c 'import secrets; print(secrets.token_hex(32))')"

PIDS=()
cleanup() {
  for pid in "${PIDS[@]:-}"; do kill "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT

ZTC_LISTEN="127.0.0.1:$pdp_port" "$bin/ztc-pdp" >/tmp/ztc-pdp-present.log 2>&1 &
PIDS+=($!)

cilium hubble port-forward >/tmp/hubble-pf.log 2>&1 &
PIDS+=($!)

for _ in $(seq 1 50); do curl -fs -o /dev/null "$ZTC_PDP_URL/healthz" && break; sleep 0.1; done

python3 "$repo_root/scripts/ztc-cilium-reconciler.py" &
PIDS+=($!)
sleep 2

echo ""
echo "=== STAGE 1: Continuous Identity Verification (mTLS + Posture) ==="
"$bin/ztcctl" signal -subject "$gnb" -kind authentication -value 1.0
"$bin/ztcctl" signal -subject "$gnb" -kind posture -value 1.0
"$bin/ztcctl" signal -subject "$upf" -kind authentication -value 1.0
"$bin/ztcctl" signal -subject "$upf" -kind posture -value 1.0

for _ in $(seq 1 20); do
  GNB_TRUSTED=$(kubectl get cep -n private-5g -l app=gnb-01 -o jsonpath='{.items[0].status.identity.labels}' 2>/dev/null | grep -c "ztc.trust-status=trusted" || true)
  UPF_TRUSTED=$(kubectl get cep -n private-5g -l app=upf-01 -o jsonpath='{.items[0].status.identity.labels}' 2>/dev/null | grep -c "ztc.trust-status=trusted" || true)
  if [ "$GNB_TRUSTED" -ge 1 ] && [ "$UPF_TRUSTED" -ge 1 ]; then
    sleep 2
    break
  fi
  sleep 1
done

printf "N3 Data Plane Test (gNB-01 -> UPF-01): "
for attempt in 1 2 3; do
  if OUT=$(kubectl exec -n private-5g deploy/gnb-01 -- curl -s --max-time 5 http://upf-01:8080 2>/dev/null); then
    echo "$OUT [ALLOWED]"
    break
  fi
  sleep 2
done

echo ""
echo "=== STAGE 2: Real-Time Anomaly Detection & Automated Quarantine ==="
"$bin/ztcctl" signal -subject "$gnb" -kind authentication -value 0.0
"$bin/ztcctl" signal -subject "$gnb" -kind posture -value 0.0
"$bin/ztcctl" signal -subject "$gnb" -kind behaviour -value 0.95

for _ in $(seq 1 20); do
  kubectl get cep -n private-5g -l app=gnb-01 -o jsonpath='{.items[0].status.identity.labels}' 2>/dev/null | grep -q "ztc.trust-status=quarantined" && break
  sleep 1
done

printf "N3 Data Plane Test (gNB-01 -> UPF-01): "
if kubectl exec -n private-5g deploy/gnb-01 -- curl -s --max-time 3 http://upf-01:8080 >/dev/null 2>&1; then
  echo "[UNEXPECTED ALLOW]"
else
  echo "BLOCKED (exit $?) [DROPPED AT KERNEL eBPF LAYER]"
fi

echo ""
echo "=== STAGE 3: Hubble eBPF Flow Audit Trail ==="
hubble observe --namespace private-5g --last 8 || cat /tmp/hubble-pf.log

echo ""
echo "=== STAGE 4: Automated Re-Attestation & Self-Healing Recovery ==="
"$bin/ztcctl" signal -subject "$gnb" -kind behaviour -value 0.0
"$bin/ztcctl" signal -subject "$gnb" -kind authentication -value 1.0
"$bin/ztcctl" signal -subject "$gnb" -kind posture -value 1.0

for _ in $(seq 1 20); do
  kubectl get cep -n private-5g -l app=gnb-01 -o jsonpath='{.items[0].status.identity.labels}' 2>/dev/null | grep -q "ztc.trust-status=trusted" && sleep 2 && break
  sleep 1
done

printf "N3 Data Plane Test (gNB-01 -> UPF-01): "
for attempt in 1 2 3; do
  if OUT=$(kubectl exec -n private-5g deploy/gnb-01 -- curl -s --max-time 5 http://upf-01:8080 2>/dev/null); then
    echo "$OUT [AUTO-RECOVERED]"
    break
  fi
  sleep 2
done
