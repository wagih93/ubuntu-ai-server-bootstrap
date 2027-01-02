# Ubuntu AI Server Bootstrap

Reusable, safety-gated tooling for turning an Ubuntu Server into a private local
AI host. The server can provide OpenAI-compatible text, vision, and future
image/TTS workloads to trusted clients over Tailscale.

The first profile is **Qwen4-35B-A3B Unbound v1.4**, accessed from **Hermes
Agent** on a second computer. The primary runtime is its Strata Compact pack; a
llama.cpp GGUF profile is retained as a portable fallback. Run one large
inference backend at a time on this single-GPU host.

## Reference hardware

| Component | Reference |
|---|---|
| CPU | AMD Ryzen 5 7500F |
| GPU | NVIDIA GeForce RTX 5060 Ti 16 GB |
| RAM | 32 GB DDR5 |
| OS | Ubuntu Server 26.04 LTS, amd64 |
| Service storage | Independent ext4 `/srv` mount |

Hardware identifiers are examples, not guesses. Confirm the real host with the
read-only inventory before applying any configuration.

## What this repository manages

- Independent boot and storage verification without disk modification.
- NVIDIA driver, Secure Boot, Docker, and NVIDIA Container Toolkit gates.
- Explicit `/srv/ai` storage for models, runtime state, metrics, secrets, and backups.
- Strata launch profiles, plus Basalt and llama.cpp Compose services.
- OpenAI-compatible health checks for Hermes or other remote clients.
- Host, GPU, container, request, queue, KV/context, and tokens-per-second telemetry.
- Tailscale/UFW access controls, backups, restore tests, and public-repository hygiene.

It does **not** install packages, start services, download models, edit `/etc`, or
expose a port automatically.

## Manual gate before deployment

1. Confirm an independent SSH session and a second recovery device.
2. Run:

   ```bash
   ./scripts/collect-host-inventory.sh ./reports
   ./scripts/validate-structure.sh
   ./scripts/phase1-health-check.sh --output-dir ./reports
   ./scripts/phase2-gpu-probe.sh --output-dir ./reports
   ./scripts/phase3-docker-probe.sh --run-gpu-test --output-dir ./reports
   ```

3. Review `docs/INSTALL-CHECKLIST.md` and `docs/IMPLEMENTATION_PLAN.md`.
4. Confirm the `/srv` service user, model files, API key file, and private
   Tailscale address. Never put a key in `.env`.
5. Apply storage and a runtime from their runbooks one step at a time.

## First Qwen4 profile

Use **Unbound v1.4 Strata Compact** on 16 GB VRAM:

- `nokeepai/Qwen4-35B-A3B-Unbound`
- 64K context
- one parallel request
- vision disabled or CPU vision
- PLE Q4
- MTP/vision off
- API key required
- Tailscale-only client access

llama.cpp remains the portable Q4_K_M fallback. Do not load both runtimes at
once. See `docs/QWEN4_SETUP.md`, `docs/HERMES_CLIENT.md`, and
`docs/MONITORING.md`.

## Model profiles

Switch between Strata, Basalt and llama.cpp models with `./scripts/model.sh`.
See `docs/MODEL_PROFILES.md`.

To preview or download the reviewed candidate model packs, see
`docs/MODEL_DOWNLOADS.md` and run `./scripts/download-models.sh`.

## Runtime workflow

```bash
cp .env.example .env
# Populate only non-secret paths and ports in .env.
# Keep 127.0.0.1 until Phase 7, then use the reviewed Tailscale IP for private
# remote access; never use 0.0.0.0.

docker compose --env-file .env \
  -f compose/llamacpp.compose.yml config

./scripts/inference-health-check.sh \
  --runtime auto \
  --base-url http://127.0.0.1:8080 \
  --output-dir ./reports
```

Strata is installed and launched natively using the reviewed commands in
`docs/PHASE_5_RUNBOOK.md`; it is not started by this repository.

## Safety boundaries

- Never format, partition, clone, or write to an NVMe disk.
- Never expose SSH, Docker, model APIs, or dashboards to the public Internet.
- Never enable the Docker TCP socket or mount the Docker socket into a container.
- Never commit `.env`, keys, reports, logs, model files, datasets, or backups.
- Keep host-changing scripts confirmation-gated and review their rollback output.
- Make public only after the checks in `docs/PUBLIC_REPOSITORY_CHECKLIST.md` pass.

## Quick checks

```bash
git status --short
./scripts/validate-structure.sh
git ls-files -ci --exclude-standard
```
