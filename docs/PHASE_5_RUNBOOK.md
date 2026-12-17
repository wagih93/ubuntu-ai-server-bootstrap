# Phase 5 Runbook — Selectable Inference Runtime

## Selected model and runtime

First target: `nokeepai/Qwen4-35B-A3B-Unbound` v1.4.

- Primary: Strata Unbound Compact + Q4 PLE, installed natively.
- Fallback: llama.cpp Q4_K_M GGUF through `compose/llamacpp.compose.yml`.
- One large runtime at a time.

## Prerequisites

- Phase 4 storage audit passes.
- Phase 3 Docker/GPU acceptance passes.
- `/srv/ai/secrets/inference_api_key` exists with reviewed ownership and mode.
- The pinned Unbound model pack and tokenizer are already verified.
- `docs/QWEN4_SETUP.md`, `docs/HERMES_CLIENT.md`, and `docs/MONITORING.md`
  are reviewed.

## Strata dry-run

```bash
STRATA_API_KEY="$(tr -d '\r\n' </srv/ai/secrets/inference_api_key)" \
strata launch \
  --preset unbound-ai-host-64k \
  --data-dir /srv/ai/inference/strata \
  --plan
```

Review model paths, PLE location, RAM/VRAM estimates, access mode, and key
handling. The installed model ID must be
`qwen4-35b-a3b-custom-unbound-v1-4-compact`.

## llama.cpp validation

`LLAMACPP_IMAGE` must be a reviewed pinned image or digest. Do not substitute
`latest`.

```bash
docker compose --env-file .env \
  -f compose/llamacpp.compose.yml config
docker compose --env-file .env \
  -f compose/llamacpp.compose.yml up -d
```

## Acceptance

```bash
./scripts/inference-health-check.sh \
  --runtime auto \
  --base-url http://127.0.0.1:8080 \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --model qwen4-35b-a3b-custom-unbound-v1-4-compact \
  --test-prompt \
  --output-dir ./reports
```

```bash
ss -ltnp | grep ':8080'
nvidia-smi
nvtop
```

Verification:

- `/health` succeeds.
- `/v1/models` returns the expected model.
- A short completion succeeds.
- `/metrics` reports or is explicitly documented as unavailable.
- Port is loopback/private only.
- The GPU sees the model process and model memory is bounded.
- One model survives the reviewed restart path.
- Hermes connects through the private network, not the public Internet.

## Failure symptoms

- Health, model discovery, or generation fails.
- Port is bound to `0.0.0.0`, `::`, or an unapproved interface.
- Request succeeds without the expected API key.
- VRAM spills into an unstable loop or swap storm.
- Both Strata and llama.cpp are resident at the same time.
- Model, key, report, or runtime secret appears in Git.

## Upgrade

1. Record the current runtime version, model checksum, and measured baseline.
2. Stop the current runtime:

   ```bash
   docker compose --env-file .env \
     -f compose/llamacpp.compose.yml down
   ```

   For Strata, use its reviewed native stop command.
3. Change one image tag/digest, engine version, or model at a time.
4. Repeat compose/launcher planning and all acceptance checks.

## Rollback

Restore the previous pinned image, model path, or runtime version and restart.
Do not remove model state until the previous service passes health checks.

## Stop point

Stop immediately on public exposure, unknown key behavior, GPU driver failure,
unbounded memory growth, or loss of the recovery SSH session. Remove the
runtime's private port allowance before troubleshooting remotely.
