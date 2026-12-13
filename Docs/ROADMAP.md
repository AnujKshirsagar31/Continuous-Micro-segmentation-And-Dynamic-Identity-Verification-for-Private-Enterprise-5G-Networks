# 5-Stage Cloud-Native Private 5G Zero Trust Roadmap

**Project:** Continuous Microsegmentation and Dynamic Identity Verification for Private Enterprise 5G Networks  
**Target Stack:** Open5GS + UERANSIM + Kubernetes (Kind) + Cilium eBPF + Hubble + Tetragon + SPIRE + Prometheus/Grafana + `ztc-pdp` (Go/Python)  
**Hardware & Cost:** MacBook Air (4+ vCPUs, 8+ GB RAM) | **₹0 (100% Free & Open-Source)**

---

## Master Progress Tracker

| Stage | Timeline | Focus & Tools | Deliverable | Status |
| :--- | :--- | :--- | :--- | :--- |
| **Stage 1** | Days 1–3 | Master the 5 core Terminal & `kubectl` commands (`cd`, `ls`, `kubectl get pods`, `kubectl logs`, `kubectl exec`) | Confidently inspect and debug running Kubernetes pods | **In Progress** |
| **Stage 2** | Days 4–10 | Install `helm` and deploy **Open5GS** (5G Core) + **UERANSIM** (`gNB` + `UE`) in Kind | Simulated 5G phone (`UE`) pinging `8.8.8.8` through `UPF` over tunnel `uesimtun0` | Pending |
| **Stage 3** | Days 11–18 | Install **Cilium Tetragon** and enforce eBPF rules on real 5G `GTP-U` (`UDP/2152`) traffic | Unauthorized shell/process in `gNB` auto-triggers `ztc-pdp` quarantine | Pending |
| **Stage 4** | Days 19–26 | Deploy **SPIRE** (cryptographic X.509 identities) & **Prometheus + Grafana** (`kube-prometheus-stack`) | Rotating cryptographic SVIDs + live SOC Grafana dashboard | Pending |
| **Stage 5** | Days 27–35 | Benchmark **Mean Time to Contain (MTTC)** & `iperf3` throughput overhead + write sponsor report | Reproducible benchmark tables, graphs & final thesis report | Pending |

---

## Stage-by-Stage Execution Plan

### Stage 1: Master the 5 Basic Terminal & Kubernetes Commands (Days 1–3)
* **Core Commands:** `cd`, `ls -la`, `kubectl get pods -n <ns>`, `kubectl logs <pod> -n <ns>`, and `kubectl exec -it <pod> -n <ns> -- <cmd>`.
* **Verification:** Inspect `gnb-01` and `upf-01` pods, read logs, and run `ip addr` inside a pod.

### Stage 2: Deploy Real 5G Software — Open5GS + UERANSIM (Days 4–10)
* **Commands:**
  * Install Helm: `brew install helm`
  * Deploy Gradiant `open5gs` and `ueransim` charts into Kind (`4 CPUs, 8 GiB RAM`).
* **Verification:** Execute `ping -I uesimtun0 8.8.8.8` inside the simulated `UE` pod to verify end-to-end 5G tunnel connectivity through `UPF`.

### Stage 3: Add Automated Runtime Attack Detection — Cilium Tetragon (Days 11–18)
* **Commands:**
  * `helm repo add cilium https://helm.cilium.io && helm repo update`
  * `helm install tetragon cilium/tetragon -n kube-system`
* **Integration:** Enforce `CiliumNetworkPolicy` on real 5G N3 `GTP-U` (`UDP/2152`) traffic and configure Tetragon to detect unauthorized shell/binary execution inside `gNB` and automatically trigger `ztc-pdp` quarantine.

### Stage 4: Add Cryptographic Identity (SPIRE) & Live SOC Dashboard (Grafana) (Days 19–26)
* **Components:**
  * Deploy **SPIRE** (`spire-server` + `spire-agent`) to issue rotating X.509-SVIDs to `gNB` and `UPF`.
  * Deploy `kube-prometheus-stack` via Helm to graph live `ztc-pdp` trust scores, N3 throughput, and Hubble packet drop spikes in **Grafana**.

### Stage 5: Measure Benchmarks & Write Sponsor / Thesis Report (Days 27–35)
* **Benchmarks to Record:**
  * **Mean Time to Contain (MTTC):** Millisecond delta from Tetragon runtime alert to first Hubble `Policy denied DROPPED` packet.
  * **Throughput Overhead:** `iperf3` speed across `uesimtun0` / N3 (`gNB` -> `UPF`) with vs. without Zero Trust enforcement.
  * **Resource Overhead:** `kubectl top pods` CPU/RAM footprint of `ztc-pdp`, `Cilium`, and `Tetragon`.
