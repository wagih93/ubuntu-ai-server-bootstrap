# AI Host Architecture

## Goals

- Serve multiple local text, vision, image, audio, and TTS workloads from one
  Ubuntu host over OpenAI-compatible private endpoints.
- Keep one large GPU-resident backend active at a time.
- Support Hermes Agent and other trusted clients over Tailscale.
- Keep model payloads, runtime state, metrics, secrets, and backups separate.
- Provide live evidence of CPU, RAM, GPU, VRAM, temperature, power, queueing,
  context use, latency, and tokens per second.

## Host layers

```text
Remote PC / device
  Hermes Agent or OpenAI-compatible client
              |
      Tailscale + API key
              v
Ubuntu AI host
  UFW -> one selected private model endpoint
  |-- Strata + Qwen4 Unbound v1.4 Compact (primary)
  |-- llama.cpp + GGUF (fallback, stopped while Strata is active)
  |-- optional image/TTS worker profiles (on demand)
  |-- Strata/llama.cpp metrics endpoint
  `-- Netdata + nvidia-smi / nvtop
```

## Reference hardware

- NVIDIA RTX 5060 Ti 16 GB
- 32 GB system RAM
- fast NVMe-backed `/srv`
- Ubuntu 26.04 LTS
- Secure Boot remains enabled

The RTX 5060 Ti cannot normally hold a full Qwen4 FP8/BF16 model. The Qwen4
profile therefore uses sparse expert placement and a disk-backed PLE table, or
the llama.cpp Q4_K_M fallback.

## Storage layout

```text
/srv/
  ai/
    models/
      qwen4/strata/
      qwen4/gguf/
      vision/
      audio/
      image/
    inference/
      strata/
      llamacpp/
      hermes/
      cache/
    secrets/                 # mode 0700; never committed
    metrics/
  containers/
    llamacpp/
    monitoring/
  projects/
  backups/
  shared/
```

`/srv` must be the reviewed Ubuntu-owned filesystem, not a Windows/NTFS mount.
Models are downloadable assets and are not backed up by default unless a
retention decision says otherwise. Runtime configuration and small state are
backed up; large model payloads can be re-fetched.

## Runtime contract

Every runtime must provide:

- OpenAI-compatible model discovery and generation.
- Explicit health and readiness endpoint.
- Model request/queue/KV/latency/token metrics when supported.
- API key authentication.
- Private loopback or Tailscale bind.
- One documented way to stop, update, and roll back.
- No Docker socket, privileged mode, or public model port.

Basalt is an optional third runtime (see `MODEL_PROFILES.md`).

Strata is the primary Qwen4 host. llama.cpp is the compatibility/fallback host.
Hermes runs on the remote PC and is a client, not another resident server.

## Network model

- SSH and model access use Tailscale.
- Model and dashboard bind to loopback by default; Tailscale/WireGuard forwarding
  or a reviewed private bind is enabled only after a second-session check.
- UFW permits only explicitly documented private paths.
- No router forwards to SSH, Docker, model, database, or dashboard ports.
- API keys live outside Git and are sent in `Authorization: Bearer ...`.
- Strata/llama.cpp CORS or Host checks are not substitutes for authentication.

## Monitoring

- **Strata monitor:** queue, slots, context, TPS, latency, experts, GPU, RAM,
  and recent requests while testing.
- **Netdata:** persistent browser dashboard for host, process, disk, network,
  and NVIDIA sensors.
- **nvtop:** on-demand GPU process/VRAM investigation.
- **Optional Prometheus/Grafana:** historical inference, node_exporter, and DCGM
  metrics. Bind privately and protect the scrape endpoints.

A custom monitor is not required unless existing endpoints cannot provide a
specific metric. See `docs/MONITORING.md`.

## Startup and exclusivity

1. Prove host, driver, Docker/NVIDIA runtime, `/srv`, and private access.
2. Start exactly one inference backend.
3. Verify the endpoint and GPU allocation.
4. Start monitoring.
5. Connect Hermes over Tailscale.
6. Before changing model/runtime, stop the active backend and verify GPU memory
   has been released.

Image and TTS services are on-demand profiles. CPU TTS is preferred. A large
diffusion/image model should not run concurrently with Qwen4 on this GPU.
