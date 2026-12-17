# Qwen4 Unbound on the 16 GB Reference Host

## Selected model

The primary model is:

- Model: `nokeepai/Qwen4-35B-A3B-Unbound`
- Revision: `v1.4`
- Runtime pack: `Qwen4-35B-A3B-Unbound-Compact.strata`
- PLE: `Qwen4-35B-A3B-PLE-Q4.gguf`
- Served model ID: `qwen4-35b-a3b-custom-unbound-v1-4-compact`
- License reported by the publisher: Apache-2.0

This is a refusal-reduced fine-tune, not a prompt preset. It still inherits
the reasoning, factual, and quantization limitations of the 35B-A3B base and
Compact pack. Use tool and shell approvals independently of model behavior.

## Installed layout

```text
/srv/ai/models/qwen4/strata/unbound-v1.4/
  Qwen4-35B-A3B-Unbound-Compact.strata
  Qwen4-35B-A3B-PLE-Q4.gguf
  tokenizer/
    tokenizer.json
    tokenizer_config.json
    chat_template.jinja
    generation_config.json
  main/compact/                 # Strata-prepared runtime data

/srv/ai/secrets/inference_api_key
/srv/ai/metrics/
```

The pinned model set is about 23 GB and is never committed.

## Installed runtime

- Strata Terminal: `0.2.33`
- Preset: `unbound-ai-host-64k`
- Context: 65536
- KV: int8
- Parallel requests: 1
- Vision: off
- MTP: off
- Effort: off
- Access: local until Phase 7
- API key: required
- Port: 8080

Start or restart it with:

```bash
STRATA_API_KEY="$(tr -d '\r\n' </srv/ai/secrets/inference_api_key)" \
strata launch \
  --preset unbound-ai-host-64k \
  --data-dir /srv/ai/inference/strata \
  --restart \
  --yes \
  --no-tui
```

For a live terminal view:

```bash
STRATA_API_KEY="$(tr -d '\r\n' </srv/ai/secrets/inference_api_key)" \
strata monitor \
  --url http://127.0.0.1:8080 \
  --credential-env STRATA_API_KEY
```

Stop it with:

```bash
strata launch --stop --preset unbound-ai-host-64k
```

## Health and performance acceptance

```bash
./scripts/inference-health-check.sh \
  --runtime strata \
  --base-url http://127.0.0.1:8080 \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --model qwen4-35b-a3b-custom-unbound-v1-4-compact \
  --test-prompt \
  --output-dir ./reports
```

Current verified baseline:

- API unauthenticated models/generation requests: 401
- VRAM: about 11.6 GB of 16 GB used while loaded at 64K
- RAM available: about 19 GB
- Serving benchmark at 64K: about 80.3 output tok/s
- p95 TTFT: about 38 ms
- p95 request latency on serving-smoke requests: about 0.40 s
- Real 195-token coding response: HTTP 200 in 2.58 s
- GPU peak observed during generation: 100%, 42 C, about 108 W

Rebenchmark after runtime, driver, context, MTP, or quantization changes.

## Remote access

After Phase 7 is approved, restart with Strata `--access tailscale` or the
reviewed Tailscale-specific address mode. Keep the key, one-slot limit, and UFW
tailnet-only allow. Never expose port 8080 to the Internet.

## llama.cpp fallback

If Strata becomes unsuitable, use the separate
`nokeepai/Qwen4-35B-A3B-Unbound-GGUF` v1.4 repository with an IQ2_M or better
build. Do not feed the `.strata` file to llama.cpp. Keep both runtimes mutually
exclusive.
