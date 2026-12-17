# Qwen4 on the 16 GB Reference Host

## Model target

`Qwen/Qwen4-35B-A3B` is a sparse MoE with a large PLE n-gram table. The name is
not a guarantee that a 35B checkpoint fits in 16 GB. FP16/BF16 and ordinary FP8
serving exceed the GPU capacity of the reference host.

## Recommended profile

Use Strata first because its current Qwen4 profile separates the model pack and
PLE table and tiers experts between VRAM, RAM, and SSD:

- Reviewed Strata release: `v0.2.33`
- Build: Compact
- Context: 64K
- Parallel requests: 1
- PLE: Q4
- Vision: off or CPU
- API key: required
- Access: local for first test, then trusted tailnet/LAN only
- Runtime monitor: Strata monitor

The native Terminal installer is the preferred deployment path. Download and
review its installer before execution:

```bash
curl -fsSL --connect-timeout 15 --max-time 120 \
  https://github.com/Niko1221/Strata/releases/latest/download/install.sh \
  -o install.sh
# Review install.sh, pin/verify the release, then execute it manually.
```

Start with the launcher plan and review every path, key, access mode, and
memory estimate:

```bash
strata launch \
  --family qwen4-35b-a3b \
  --model Compact \
  --context 64k \
  --parallel 1 \
  --vision off \
  --access local \
  --new-key \
  --port 8080 \
  --plan
```

Only after reviewing the plan:

```bash
strata launch \
  --family qwen4-35b-a3b \
  --model Compact \
  --context 64k \
  --parallel 1 \
  --vision off \
  --access local \
  --new-key \
  --port 8080 \
```

Keep that non-`--no-tui` session open during the first tests so Strata's model
and performance monitor remains on screen. Once operation is proven, a reviewed
background launch may add `--no-tui`.

Store the key displayed by the actual Strata launch in
`/srv/ai/secrets/inference_api_key` with mode `0600`; do not copy it into
launch commands, `.env`, reports, or Git.

Benchmark MTP on and off. Disable MTP if model startup or VRAM stability is worse.
Do not enable a second large runtime simultaneously.

## llama.cpp fallback

Use a current CUDA llama.cpp image with a reviewed pinned tag/digest and the
official Q4_K_M GGUF. The Compose profile intentionally requires
`LLAMACPP_IMAGE` and `LLAMACPP_MODEL_FILE` to be set:

```bash
docker compose --env-file .env \
  -f compose/llamacpp.compose.yml config

docker compose --env-file .env \
  -f compose/llamacpp.compose.yml up -d
```

Start with 64K context, one parallel slot, and all compute layers on GPU.
The `/srv/ai/models/qwen4/gguf` model payload is local and never committed.

## Enable the remote tailnet path

After Phase 7's UFW and second-session checks pass:

- Strata: stop the local profile, then relaunch the same preset with
  `--access lan`; UFW permits port 8080 only on `tailscale0`.
- llama.cpp: set `INFERENCE_BIND_ADDRESS` to the reviewed Tailscale IP returned
  by `tailscale ip -4`, never `0.0.0.0`.
- Verify the endpoint from the Hermes PC and confirm the same port is unreachable
  from an untrusted network.

## Acceptance

```bash
./scripts/inference-health-check.sh \
  --runtime strata \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --model qwen4-35b-a3b \
  --test-prompt \
  --output-dir ./reports
```

Also verify:

- GPU and host process allocation with `nvidia-smi` and `nvtop`.
- `/metrics` shows queue, context, TTFT, latency, and generation throughput.
- A second client can use the endpoint only through the private network.
- The model survives the intended restart workflow.
- `ss -ltnp` shows no public model bind.

## Known limits

- The 1M-token advertised context is not a 16 GB serving target.
- Hermes needs a large context because its tool/system schema is substantial.
- A 64K context is the first practical target; lower it only if memory pressure
  is observed and then reassess Hermes compatibility.
- Compact is a quality/speed tradeoff. Compare its outputs against Q4_K_M before
  choosing it for critical coding work.
- Measure TPS on this machine; published results from other GPUs are not an SLA.
