# Environment Configuration Manual Steps

Generated from read-only checks at: `2026-12-14T23:47:37Z`

Last updated: `2026-12-17T09:15:17Z`

Check summary:

- ✅ `validate-structure`
- ✅ `collect-host-inventory`
- ✅ `phase1-health-check`
- ✅ `phase2-gpu-probe`
- ✅ `phase3-docker-probe`
- ❌ `phase4-storage-audit`
- ❌ `phase5-ollama-health-check`
- ❌ `phase6-health-snapshot`
- ❌ `phase7-tailnet-audit`

Logs are in:

- `reports/env-check-20261214T234737Z/summary.csv`
- `reports/env-check-20261214T234737Z/*.log`

---

## 1) Phase 2 (GPU driver stack) — completed

Previously observed issues:

- `nvidia-smi` missing
- `dkms` missing
- NVIDIA module signer empty while Secure Boot is enabled
- `aplay` missing (warning in `ubuntu-drivers`)

Applied actions:

```bash
sudo apt-get update
sudo apt-get install alsa-utils dkms
sudo apt-get install nvidia-driver-620-open
sudo reboot
```

Verification passed after reboot:

```bash
nvidia-smi
dkms status
modinfo -F signer nvidia
./scripts/phase2-gpu-probe.sh --output-dir ./reports
```

Verified state:

- `nvidia-smi`: NVIDIA driver `620.73.04`, CUDA UMD `13.5`
- `dkms`: `nvidia/620.73.04` installed for kernel `7.0.0-48-generic`
- Secure Boot: enabled
- NVIDIA module signer: `wajih-llm Secure Boot Module Signature key`
- Phase 2 probe: passed

No further Phase 2 action is required unless the kernel or driver changes.

---

## 2) Phase 3 (Docker + NVIDIA runtime) — completed

Previously observed issue:

- `docker` command missing

Applied actions:

```bash
sudo apt-get update
sudo apt-get install docker.io docker-compose-v2 nvidia-container-toolkit
sudo nvidia-ctk runtime configure --runtime=docker
sudo install -d -m 755 /etc/docker
sudo install -m 644 templates/phase3/docker/daemon.json /etc/docker/daemon.json
sudo systemctl enable --now docker
sudo systemctl restart docker
```

Verification passed:

```bash
./scripts/phase3-docker-probe.sh --output-dir ./reports
./scripts/phase3-docker-probe.sh --run-gpu-test --output-dir ./reports
```

Verified state:

- Docker service: active
- Docker Engine: `29.1.3`
- Docker Compose: `2.40.3`
- Docker endpoint: Unix socket only; no TCP endpoint
- NVIDIA container runtime: registered
- GPU container test: passed with `nvidia/cuda:12.4.1-base-ubuntu22.04`
- Container-visible GPU: NVIDIA GeForce RTX 5060 Ti

The user `wajih` is a member of the `docker` group. A fresh login session is
required for that group membership to apply to the default shell.

No further Phase 3 action is required unless Docker, the NVIDIA Container
Toolkit, or group membership changes.

---

## 3) Fix Phase 4 (`/srv` layout)

Observed issue:

- Required `/srv` subdirectories are missing

Manual actions (replace `<service-user>`/`<service-group>`):

```bash
sudo ./scripts/phase4-apply-srv-layout.sh \
  --confirm I_UNDERSTAND_PHASE4_HOST_CHANGES \
  --service-user "<service-user>" \
  --service-group "<service-group>"
```

Then verify:

```bash
./scripts/phase4-storage-audit.sh \
  --service-user "<service-user>" \
  --service-group "<service-group>" \
  --output-dir ./reports
```

---

## 4) Fix Phase 5 (Ollama inference service)

Observed issue:

- Health check failed because Docker/service stack is not running yet

Manual actions:

```bash
docker compose -f compose/phase5-ollama.compose.yml config
docker compose -f compose/phase5-ollama.compose.yml up -d
curl -fsS http://127.0.0.1:11434/api/pull \
  -H 'Content-Type: application/json' \
  -d '{"name":"tinyllama:1.1b"}'
```

Then verify:

```bash
./scripts/phase5-ollama-health-check.sh \
  --check-model \
  --model tinyllama:1.1b \
  --check-restart \
  --output-dir ./reports
```

---

## 5) Fix Phase 6 (monitoring/recovery checks)

Observed issues:

- Docker inactive
- `nvidia-smi` missing
- `sensors` missing

Manual actions:

```bash
sudo apt-get install lm-sensors
```

Then rerun:

```bash
./scripts/phase6-health-snapshot.sh --output-dir ./reports
```

For restore validation (when backup archive exists):

```bash
sudo ./scripts/phase6-restore-test.sh \
  --confirm I_UNDERSTAND_PHASE6_HOST_CHANGES \
  --backup-archive /srv/backups/<backup-file>.tar.zst
```

---

## 6) Fix Phase 7 (Tailscale + UFW hardening)

Observed issue:

- `tailscale` command missing

Manual actions:

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo systemctl enable --now tailscaled
sudo tailscale up
```

Apply reviewed UFW policy:

```bash
sudo ./scripts/phase7-apply-ufw-tailnet.sh \
  --confirm I_UNDERSTAND_PHASE7_HOST_CHANGES \
  --tailscale-interface tailscale0 \
  --ssh-port 22
```

After second-session verification:

```bash
sudo ./scripts/phase7-apply-ufw-tailnet.sh \
  --confirm I_UNDERSTAND_PHASE7_HOST_CHANGES \
  --tailscale-interface tailscale0 \
  --ssh-port 22 \
  --enable-ufw
```

Then verify:

```bash
./scripts/phase7-tailnet-audit.sh --output-dir ./reports
```

Also manually verify router has **no forwarded** SSH/Docker/database/inference ports.
