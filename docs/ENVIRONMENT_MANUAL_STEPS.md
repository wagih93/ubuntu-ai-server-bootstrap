# Environment Configuration Manual Steps

This is the manual host-work queue. It is not an installer and is never run
automatically.

## Completed checks

- ✅ Phase 1: SSH, base packages, and time synchronization
- ✅ Phase 2: NVIDIA 620.73.04, CUDA 13.5, DKMS, Secure Boot signing
- ✅ Phase 3: Docker 29.1.3, Compose 2.40.3, NVIDIA container runtime
- ✅ Phase 4: `/srv` AI/model/runtime/secret/metrics layout
- ✅ Phase 5 local target: Strata Unbound v1.4 Compact, 64K, API key

The current shell may have stale Docker-group membership; start a fresh login
session rather than running model containers with `sudo`.

## 1) Phase 4 — Completed

Applied for `wajih:wajih` and verified:

```bash
sudo ./scripts/phase4-apply-srv-layout.sh \
  --confirm I_UNDERSTAND_PHASE4_HOST_CHANGES \
  --service-user "<service-user>" \
  --service-group "<service-group>"

./scripts/phase4-storage-audit.sh \
  --service-user "<service-user>" \
  --service-group "<service-group>" \
  --output-dir ./reports
```

The audit passed with separate model, Strata, llama.cpp, secret, metrics, and
container state directories on `/srv`.

## 2) Phase 5 — Unbound Qwen4 installed locally

The secret file and API key are present outside Git with mode `0600`.

### Active runtime: Strata

Installed and running:

```bash
strata launch --preset unbound-ai-host-64k
```

Current model:

- `nokeepai/Qwen4-35B-A3B-Unbound` v1.4
- Compact `.strata` + Q4 PLE, 23 GB total
- 64K context, int8 KV, one parallel request, MTP/vision off
- Private localhost endpoint at `http://127.0.0.1:8080/v1`
- API unauthenticated models/generation requests return 401
- About 80.3 output tok/s and 38-40 ms p95 TTFT

### Fallback: llama.cpp

1. Pin a tested CUDA image in `.env`.
2. Put the approved Q4_K_M GGUF under the configured model path.
3. Review and start:

```bash
docker compose --env-file .env \
  -f compose/llamacpp.compose.yml config
docker compose --env-file .env \
  -f compose/llamacpp.compose.yml up -d
```

Never run Strata and llama.cpp with Qwen4 resident at the same time.

### Runtime acceptance

```bash
./scripts/inference-health-check.sh \
  --runtime strata \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --model qwen4-35b-a3b-custom-unbound-v1-4-compact \
  --test-prompt \
  --output-dir ./reports
```

See `docs/QWEN4_SETUP.md` for expected model details and stop conditions.

## 3) Phase 6 — Monitoring and recovery

Install Netdata from the reviewed Ubuntu package/source and bind it privately.
Use `nvtop` for per-process GPU inspection. Enable history with Prometheus,
node_exporter, DCGM Exporter, and Grafana only after a separate private-network
review.

```bash
./scripts/phase6-health-snapshot.sh \
  --base-url http://127.0.0.1:8080 \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --output-dir ./reports
```

For restore validation when an archive exists:

```bash
sudo ./scripts/phase6-restore-test.sh \
  --confirm I_UNDERSTAND_PHASE6_HOST_CHANGES \
  --backup-archive /srv/backups/<backup-file>.tar.zst
```

## 4) Remote Hermes client

Configure Hermes on the second PC using `docs/HERMES_CLIENT.md`. Store its key
only in the client's local `.env`. The model now provides the required 64K
context. Keep compression and smart/manual approvals enabled. Do not use the
networked `--yolo` profile.

## 5) Phase 7 — Tailscale and UFW

Authenticate Tailscale manually, then verify a second tailnet SSH session before
changing UFW:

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

Permit only the approved inference/dashboard path on the tailnet. Never forward
these ports from the router.

## 6) Before publishing the repository

Run `docs/PUBLIC_REPOSITORY_CHECKLIST.md`. Resolve every secret, host-data,
history, report, model, or generated-file concern before changing visibility.
