#!/usr/bin/env bash
# Select one inference profile. Prints the commands by default; --apply runs them.
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
env_file="$root/.env"

fail() { printf 'ERROR: %s\n' "$1" >&2; exit 1; }

usage() {
    cat <<'USAGE'
Usage:
  ./scripts/model.sh list
  ./scripts/model.sh show <profile>
  ./scripts/model.sh fetch <profile>            Print how to get the model (downloads nothing)
  ./scripts/model.sh start <profile> [--apply]
  ./scripts/model.sh stop <profile> [--apply]

Without --apply, start and stop only print the commands.
USAGE
}

load_profile() {
    [[ "$1" =~ ^[a-z0-9-]+$ ]] || fail "Invalid profile name: $1"
    local file="$root/profiles/$1.profile"
    [[ -f "$file" ]] || fail "Unknown profile: $1 (run: $0 list)"
    # Tracked repository file, not user input.
    # shellcheck source=/dev/null
    source "$file"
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

compose() {
    local file="$1"
    shift
    local args=(docker compose)
    [[ -f "$env_file" ]] && args+=(--env-file "$env_file")
    run "${args[@]}" -f "$root/compose/$file" "$@"
}

# Refuse to load a second model onto the single GPU.
require_free_gpu() {
    local used
    command -v nvidia-smi >/dev/null 2>&1 || fail "nvidia-smi not found"
    used="$(nvidia-smi --query-compute-apps=pid --format=csv,noheader)" || fail "nvidia-smi failed"
    [[ -z "$used" ]] || fail "The GPU is in use (PID: ${used//$'\n'/ }). Stop the active backend first."
}

require_key() {
    key_file="$(env_value INFERENCE_API_KEY_FILE /srv/ai/secrets/inference_api_key)"
    [[ -s "$key_file" ]] || fail "API key file missing or empty: $key_file"
}

strata_cmd() {
    local data_dir
    data_dir="$(env_value INFERENCE_STATE_DIR /srv/ai/inference)/strata"
    if [[ "$action" == "stop" ]]; then
        if [[ -n "${STRATA_PRESET:-}" ]]; then
            run strata launch --stop --preset "$STRATA_PRESET"
        else
            run strata launch --stop
        fi
        return
    fi
    local args=(strata launch)
    if [[ -n "${STRATA_PRESET:-}" ]]; then
        args+=(--preset "$STRATA_PRESET")
    else
        args+=(--family "$STRATA_FAMILY" --model "$STRATA_MODEL" --context "$STRATA_CONTEXT"
            --parallel 1 --vision off --access local --port "$(env_value STRATA_PORT 8080)")
    fi
    args+=(--data-dir "$data_dir" --restart --yes --no-tui)
    run_with_key "${args[@]}"
}

# The key goes through the environment, never the argument list or the output.
run_with_key() {
    printf '+ STRATA_API_KEY=<from key file>'
    printf ' %q' "$@"
    printf '\n'
    if [[ "$apply" -eq 1 ]]; then
        STRATA_API_KEY="$(tr -d '\r\n' <"$key_file")" "$@"
    fi
}

action="${1:-}"
case "$action" in
list)
    for file in "$root"/profiles/*.profile; do
        name="$(basename "$file" .profile)"
        (load_profile "$name" && printf '%-26s %-9s %-13s %s\n' "$name" "$RUNTIME" "$STATUS" "$SUMMARY")
    done
    exit 0
    ;;
show | fetch | start | stop) [[ $# -ge 2 ]] || fail "Missing profile name" ;;
-h | --help | "") usage; exit 0 ;;
*) fail "Unknown command: $action" ;;
esac

name="$2"
apply=0
if [[ $# -ge 3 ]]; then
    [[ $# -eq 3 && "$3" == "--apply" ]] || fail "Unknown argument: ${*:3}"
    apply=1
fi
load_profile "$name"

case "$action" in
show)
    cat "$root/profiles/$name.profile"
    ;;
fetch)
    case "$RUNTIME" in
    basalt)
        printf 'hf download %s %s --local-dir %s/basalt\n' \
            "$BASALT_PACK_REPO" "$BASALT_PACK_FILE" "$(env_value MODELS_DIR /srv/ai/models)"
        ;;
    strata)
        if [[ -n "${STRATA_PRESET:-}" ]]; then
            printf 'Already installed; see docs/QWEN4_SETUP.md\n'
        else
            printf 'strata launch --plan --family %s --model %s --context %s\n' \
                "$STRATA_FAMILY" "$STRATA_MODEL" "$STRATA_CONTEXT"
            printf 'Review the plan. The first start downloads the model into the Strata data directory.\n'
        fi
        ;;
    llamacpp)
        printf 'Place the GGUF at %s/%s\n' "$(env_value MODELS_DIR /srv/ai/models)" "$LLAMACPP_MODEL_FILE"
        ;;
    esac
    ;;
start | stop)
    if [[ "$action" == "start" && "$apply" -eq 1 ]]; then
        require_free_gpu
        require_key
    fi
    case "$RUNTIME" in
    strata) strata_cmd ;;
    basalt)
        export BASALT_CONFIG_FILE="$root/$BASALT_CONFIG"
        if [[ "$action" == "stop" ]]; then
            compose basalt.compose.yml down
        else
            if [[ "$apply" -eq 1 ]]; then
                pack="$(env_value MODELS_DIR /srv/ai/models)/basalt/$BASALT_PACK_FILE"
                [[ -f "$pack" ]] || fail "Model pack not found: $pack (run: $0 fetch $name)"
            fi
            compose basalt.compose.yml up -d
        fi
        ;;
    llamacpp)
        export LLAMACPP_MODEL_FILE
        if [[ "$action" == "stop" ]]; then
            compose llamacpp.compose.yml down
        else
            compose llamacpp.compose.yml up -d
        fi
        ;;
    *) fail "Unknown runtime in profile: $RUNTIME" ;;
    esac
    if [[ "$apply" -eq 0 ]]; then
        printf 'Dry run. Add --apply to execute.\n'
    fi
    ;;
esac
