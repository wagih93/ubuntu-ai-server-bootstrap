# Phase 6 Runbook — Monitoring, Backup, and Recovery

## Prerequisites

- Phase 5 inference acceptance passes.
- `templates/phase6/backup-manifest.yaml` is reviewed for the selected runtime.
- `docs/MONITORING.md` is reviewed.
- A backup archive exists for restore testing.

## Live monitoring

Use Strata's monitor for application-level request/KV/TPS telemetry. For a
browser dashboard, install and bind Netdata privately. Use `nvtop` for per-process
GPU troubleshooting. No custom dashboard is needed for the first deployment.

Capture a model-aware snapshot:

```bash
./scripts/phase6-health-snapshot.sh \
  --base-url http://127.0.0.1:8080 \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --output-dir ./reports
```

Install optional Prometheus/Grafana history only after private networking and
authentication are approved. Scrape Strata or llama.cpp metrics locally and
add node_exporter/DCGM Exporter.

## Restore test

```bash
sudo ./scripts/phase6-restore-test.sh \
  --confirm I_UNDERSTAND_PHASE6_HOST_CHANGES \
  --backup-archive /srv/backups/<backup-file>.tar.zst \
  --expected-path "<expected-restored-path>"
```

## Acceptance

- Model and host dashboards both respond over a private path.
- CPU, RAM, GPU/VRAM, temperature, power, queue, context, TTFT, latency, and
  prompt/decode TPS are visible or explicitly marked unavailable.
- One repeatable benchmark records the runtime, model, quantization, context,
  concurrency, MTP state, prompt/output lengths, and median TPS.
- Restore remains isolated under `/srv/backups`.
- Alert thresholds and log retention are configured.
- Monitoring endpoints do not expose secrets or become public.

## Failure symptoms

- Runtime is healthy but model throughput metrics are absent without a
  documented fallback.
- Dashboard or scrape endpoint is public or unauthenticated outside loopback.
- Docker/GPU health fails.
- Restore target escapes `/srv/backups`.
- Backup includes model payloads unexpectedly.

## UPS baseline

Stop inference, wait for GPU memory release, stop optional containers, and
then shut down. Test one controlled power-failure recovery procedure and record
startup order, timings, and model-health result.

## Rollback

- Stop the dashboard/monitoring process without stopping the model unless it is
  the source of failure.
- Remove only the specifically reviewed restore-test directory.
- Re-run the health snapshot.

## Stop point

Stop on public monitoring exposure, uncertain backup integrity, or an
unbounded restore path. Keep the active SSH session until rollback is verified.
