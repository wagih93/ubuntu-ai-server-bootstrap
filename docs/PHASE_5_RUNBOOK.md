# Phase 5 Runbook — First Local Inference Service (Ollama)

## Selected engine

- **Ollama** (smallest operational path for local GPU-backed inference)

## Prerequisites

- Phase 4 acceptance checks have already passed.
- Docker/NVIDIA runtime validation from Phase 3 passes.
- `/srv/ai/models` and `/srv/containers` exist with reviewed permissions.
- You reviewed:
  - `compose/phase5-ollama.compose.yml`
  - `scripts/phase5-ollama-health-check.sh`

## Apply sequence

1. Validate compose configuration:

   ```bash
   docker compose -f compose/phase5-ollama.compose.yml config
   ```

2. Start the service:

   ```bash
   docker compose -f compose/phase5-ollama.compose.yml up -d
   ```

3. Pull one representative model:

   ```bash
   curl -fsS http://127.0.0.1:11434/api/pull \
     -H 'Content-Type: application/json' \
     -d '{"name":"tinyllama:1.1b"}'
   ```

4. Run acceptance checks:

   ```bash
   ./scripts/phase5-ollama-health-check.sh \
     --check-model \
     --model tinyllama:1.1b \
     --check-restart \
     --output-dir ./reports
   ```

## Exact acceptance checks

```bash
docker exec ollama sh -c 'test -c /dev/nvidia0 || test -c /dev/nvidiactl'
curl -fsS http://127.0.0.1:11434/api/tags
curl -fsS http://127.0.0.1:11434/api/generate \
  -H 'Content-Type: application/json' \
  -d '{"model":"tinyllama:1.1b","prompt":"Return OK in one short line.","stream":false}'
docker restart ollama
curl -fsS http://127.0.0.1:11434/api/tags
```

## Verification output

- Compose uses pinned image `ollama/ollama:0.6.4`.
- Port binding is loopback-only (`127.0.0.1:11434`).
- Health check report exists at `./reports/phase5-ollama-health-check-*.txt`.
- Representative prompt returns a response payload.
- Model remains available after restart.

## Failure symptoms

- Health-check script exits non-zero with `FAIL:`.
- GPU device nodes are not visible in container.
- Health endpoint fails.
- Prompt test fails.
- Service binds to `0.0.0.0` or `::` on inference port.

## Upgrade commands

```bash
docker compose -f compose/phase5-ollama.compose.yml pull
docker compose -f compose/phase5-ollama.compose.yml up -d
./scripts/phase5-ollama-health-check.sh \
  --check-model \
  --model tinyllama:1.1b \
  --output-dir ./reports
```

## Rollback commands

1. Edit `compose/phase5-ollama.compose.yml` back to the previous image tag.
2. Redeploy:

   ```bash
   docker compose -f compose/phase5-ollama.compose.yml up -d
   ./scripts/phase5-ollama-health-check.sh --output-dir ./reports
   ```

## Documented stop point

Stop Phase 5 immediately if:

- The service binds publicly on inference port.
- GPU is not visible inside the container.
- Prompt generation fails after model pull.
- Persistent model state is lost after restart.
