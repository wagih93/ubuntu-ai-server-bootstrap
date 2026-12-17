# Monitoring and Performance

No custom monitoring daemon is required for the first release. The existing
engines already expose model telemetry; host tools provide the hardware view.

## Live screen

Keep the Strata monitor open while serving Qwen4. It includes model state,
request queue, prompt/decode throughput, context, expert placement, GPU, VRAM,
temperature, power, PCIe, CPU, RAM, disk, and recent requests.

For llama.cpp, use:

```bash
./scripts/inference-health-check.sh \
  --runtime llamacpp \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --output-dir ./reports
```

Its `/metrics` endpoint is enabled by the Compose profile. Use `nvtop` in a
second terminal to inspect GPU processes and VRAM attribution.

## Always-on host dashboard

Install Netdata natively and configure its NVIDIA SMI collector from the
reviewed host package. Bind it to loopback or Tailscale only. Do not mount the
Docker socket merely to obtain container metrics.

Netdata covers CPU, memory, disk, network, process, and GPU utilization, memory,
temperature, fan, clocks, power, and PCIe counters.

## Optional history

For time-series and alerting, add a private Prometheus/Grafana profile with:

- Strata or llama.cpp metrics endpoint
- node_exporter
- NVIDIA DCGM Exporter

Bind every port to loopback or the tailnet management subnet. Authentication is
required when the endpoint leaves loopback. Do not scrape a secret-bearing
endpoint through a public URL.

## Acceptance metrics

Record at least:

- prompt tokens/second and decode tokens/second
- time to first token and inter-token latency
- requests queued/running and active slots
- context and KV cache use
- prompt cache hits and speculative token acceptance when enabled
- GPU utilization, VRAM used/total, temperature, power, and processes
- CPU use, system RAM, swap, model-file I/O, and NVMe utilization
- service restart count and health failures

Use a fixed prompt length and output length for repeatable before/after tests.
Run each benchmark three times after warm-up and record the median.

## Quick benchmark envelope

```bash
# Warm-up
# Run one 1K-prompt / 256-token request.

# Repeated checks should use:
# - same model/runtime/quantization
# - context 64K
# - one parallel request
# - vision disabled
# - MTP either consistently on or consistently off
# - no other GPU workload
```

Do not claim exact TPS from a different GPU benchmark. The only valid figure for
this host is one measured on the host with all configuration fields recorded.
