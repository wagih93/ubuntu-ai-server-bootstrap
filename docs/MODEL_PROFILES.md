# Model Profiles (RTX 5060 Ti 16 GB, 32 GB RAM)

One profile is one model on one runtime. Run one at a time.

```bash
./scripts/model.sh list
./scripts/model.sh fetch qwen4-basalt
./scripts/model.sh start qwen4-basalt           # dry run
./scripts/model.sh start qwen4-basalt --apply
./scripts/model.sh stop qwen4-basalt --apply
```

## Status

Only `qwen4-unbound-strata` has been measured on this host. `candidate`
profiles should fit according to upstream documentation but are untested here.
`experimental` profiles are close to the memory limit. `fallback` is the
portable llama.cpp route.

| Profile | Note |
|---|---|
| `qwen4-unbound-strata` | Current default; settings stay in the existing preset |
| `qwen4-strata`, `qwen4-basalt`, `qwen4-llamacpp` | Same base model on three runtimes, for comparison |
| `mistral5-nano-strata` | 95B model. Close other services; expect RAM pressure and SSD reads. The plan may say it needs more free RAM |
| `qwen38-flash-next-strata` | 125B model. Same caution |
| `muse-glimmer-strata`, `inkling2-mini-strata`, `gemma4-basalt` | Smaller alternatives |

Left out on purpose:

- **Mistral 5 Nano on Basalt:** the published pack is 55.15 GiB, more than the
  48 GB of VRAM plus RAM.
- **Mistral 5 Nano on llama.cpp:** the pinned image (b13409) has no
  `nemochonk` architecture, and no GGUF has been reviewed for this host.

## Before the first run

**llama.cpp:** if your existing `.env` has `LLAMACPP_GPU_LAYERS=999`, change it
to `auto`. A fixed layer count stops `--fit` from adjusting it.

**Disk:** check free space on `/srv`. Approximate Strata 0.2.44 downloads are
72 GB (Flash-Next), 38 GB (Mistral 5 Nano), 27-31 GB (Qwen4 Compact), 17 GB
(Muse Glimmer) and 14 GB (Inkling 2 Mini).

**Strata:** the host runs 0.2.33 (see `QWEN4_SETUP.md`); these profiles were
written against 0.2.44. Record the current baseline, run `strata update`, then
recheck the Unbound preset. Run the `fetch` plan and confirm the model, size and
context before `start --apply`.

**Basalt:** needs NVIDIA driver 580 or newer and the NVIDIA Container Toolkit.

```bash
sudo install -d -o 1000 -g 1000 /srv/ai/inference/basalt
sudo install -d /srv/ai/models/basalt
BASALT_CONFIG_FILE="$PWD/config/basalt/qwen4.json" \
  docker compose -f compose/basalt.compose.yml build
```

The container runs as uid 1000, so the API key file must be readable by that
user. Do not make it world-readable.

## Acceptance

```bash
./scripts/inference-health-check.sh --runtime basalt \
  --api-key-file /srv/ai/secrets/inference_api_key \
  --model qwen4 --test-prompt --output-dir ./reports
```

Take the model ID from `/v1/models` for Strata and llama.cpp (`MODEL_ID=auto`).
Update the Hermes model ID and context length to match (`HERMES_CLIENT.md`).
Promote a profile to `verified` only after this check passes and VRAM, RAM, swap
and tokens per second are recorded.

## Adding a model

1. Check the publisher's model card, license, pack size and runtime support.
2. Compare the size with about 16 GB VRAM plus the free part of 32 GB RAM.
3. Copy the closest file in `profiles/` (and `config/basalt/` for Basalt).
4. Dry-run, start, run the acceptance check, then change `STATUS`.
