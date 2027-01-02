#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$root/.env"
apply=0
include_experimental=0
strata_only=0
basalt_only=0

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    exit 1
}

usage() {
    cat <<'EOF'
Usage:
  ./scripts/download-models.sh [--apply] [--include-experimental] [--strata-only|--basalt-only]

Dry-run by default. --apply downloads candidate Strata/Basalt model packs.
The script stops each Strata server after it has been started for download.
EOF
}

env_value() {
    local value=""
    [[ -f "$env_file" ]] && value="$(sed -n "s/^$1=//p" "$env_file" | tail -n 1)"
    printf '%s' "${value:-$2}"
}

run() {
    printf '+'
    printf ' %q' "$@"
    printf '\n'
    if [[ "$apply" -eq 1 ]]; then "$@"; fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --apply) apply=1 ;;
    --include-experimental) include_experimental=1 ;;
    --strata-only) strata_only=1 ;;
    --basalt-only) basalt_only=1 ;;
    -h|--help) usage; exit 0 ;;
    *) fail "Unknown argument: $1" ;;
    esac
    shift
done

[[ "$strata_only" -eq 0 || "$basalt_only" -eq 0 ]] || fail "Choose --strata-only or --basalt-only, not both"

for command_name in df strata; do
    command -v "$command_name" >/dev/null 2>&1 || fail "Required command not found: $command_name"
done

models_dir="$(env_value MODELS_DIR /srv/ai/models)"
inference_dir="$(env_value INFERENCE_STATE_DIR /srv/ai/inference)"
key_file="$(env_value INFERENCE_API_KEY_FILE /srv/ai/secrets/inference_api_key)"

printf 'Available space on /srv: '
df -h /srv | tail -n 1 | awk '{print $4}'

strata_profiles=(
    "qwen4-strata:qwen4-35b-a3b:Compact:64k"
    "inkling2-mini-strata:inkling-2-mini:SQ-15:32k"
    "muse-glimmer-strata:inkling-2-mini:GSQ-RCO-IQ3_S:32k"
)
basalt_profiles=(
    "qwen4-basalt:jesdga/Qwen4-35B-A3B-Basalt:Qwen4-35B-A3B-NVFP4.basalt"
    "gemma4-basalt:jesdga/Gemma-4-Basalt:Gemma-4-26B-A4B-it-NVFP4-F8.basalt"
)

if [[ "$include_experimental" -eq 1 ]]; then
    strata_profiles+=(
        "mistral5-nano-strata:nemochonk:Compact:32k"
        "qwen38-flash-next-strata:qwen:q2_0:32k"
    )
fi

if [[ "$basalt_only" -eq 0 ]]; then
    printf '\nStrata downloads:\n'
    for item in "${strata_profiles[@]}"; do
        IFS=: read -r name family model context <<<"$item"
        printf '  %s: ' "$name"
        strata launch --plan --family "$family" --model "$model" --context "$context" --vision off --mtp off --no-tui 2>&1 \
            | grep -E 'model |download |Nothing was changed|not found|no model|no model family' | head -n 4
        if [[ "$apply" -eq 1 ]]; then
            [[ -s "$key_file" ]] || fail "API key file missing or empty: $key_file"
            STRATA_API_KEY="$(tr -d '\r\n' <"$key_file")" \
                strata launch --family "$family" --model "$model" --context "$context" --vision off --mtp off \
                --parallel 1 --access local --port 8080 --data-dir "$inference_dir/strata" --restart --yes --no-tui
            run strata launch --stop
        fi
    done
fi

if [[ "$strata_only" -eq 0 ]]; then
    printf '\nBasalt downloads:\n'
    if command -v hf >/dev/null 2>&1; then
        hf_command="hf"
    elif command -v huggingface-cli >/dev/null 2>&1; then
        hf_command="huggingface-cli"
    else
        hf_command=""
    fi

    for item in "${basalt_profiles[@]}"; do
        IFS=: read -r name repo file <<<"$item"
        target="$models_dir/basalt/$file"
        if [[ -f "$target" ]]; then
            printf '  %s: already present (%s)\n' "$name" "$target"
            continue
        fi
        printf '  %s: download %s/%s\n' "$name" "$repo" "$file"
        if [[ "$apply" -eq 1 ]]; then
            [[ -n "$hf_command" ]] || fail "Install the Hugging Face CLI: python3 -m pip install --user -U huggingface_hub"
            mkdir -p "$models_dir/basalt"
            if [[ "$hf_command" == "hf" ]]; then
                run hf download "$repo" "$file" --local-dir "$models_dir/basalt"
            else
                run huggingface-cli download "$repo" "$file" --local-dir "$models_dir/basalt"
            fi
        fi
    done
fi

if [[ "$apply" -eq 0 ]]; then
    printf '\nDry run complete. Add --apply to download.\n'
else
    printf '\nDownload pass complete. Re-run anytime to resume or finish missing models.\n'
fi
