# Model Download and Update Runbook

## Latest versions checked

- Strata: `0.2.33`, control and shape engine `0.1.83`; the update feed reports
  both are current for this host.
- Basalt: latest release is `v0.12.0`; the repository compose pin uses the
  reviewed source commit `09a63c28966a905ba28752d74fd99a7ce970c961`.

No model payload or secret is committed.

## Prerequisites

- Keep at least 200 GB free under `/srv`.
- Do not run another GPU workload while downloading or starting Strata.
- The Hugging Face CLI is required only for Basalt packs.
- Strata requires its API key file at
  `/srv/ai/secrets/inference_api_key`.

## Install optional Basalt download client

This is a user-level Python package install and does not change `/srv`:

```bash
python3 -m pip install --user -U huggingface_hub
```

## Preview downloads

The script does not change the host in this mode:

```bash
./scripts/download-models.sh
./scripts/download-models.sh --include-experimental
```

## Download models

Download all reviewed candidate Strata and Basalt profiles:

```bash
./scripts/download-models.sh --apply
```

Download only Strata or only Basalt:

```bash
./scripts/download-models.sh --apply --strata-only
./scripts/download-models.sh --apply --basalt-only
```

Run the same command again to resume or finish a partial download. Strata
launches each model briefly for its first setup/download, then stops it.

Experimental 95B Mistral and 125B Qwen3.8 profiles require `--include-experimental`
and should only be run after a separate memory and VRAM check.

## Basalt image

Build or update the pinned Basalt image after the model packs are present:

```bash
BASALT_CONFIG_FILE="$PWD/config/basalt/qwen4.json" \
  docker compose -f compose/basalt.compose.yml build
```

The resulting image is not started automatically.

## Manual acceptance

```bash
df -h /srv
strata models list
find /srv/ai/models/basalt -maxdepth 1 -type f -printf '%f %s bytes\n'
strata update --check --output json
docker compose -f compose/basalt.compose.yml config
./scripts/validate-structure.sh
```

## Stop point

Stop before GPU-experimental downloads if free disk falls below 200 GB, Strata
cannot reach the update feed, the GPU is already occupied, or Basalt HF
downloads fail integrity checks.
