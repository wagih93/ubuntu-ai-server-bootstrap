#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"
base_url="http://127.0.0.1:11434"
port="11434"
container_name="ollama"
model_name=""
check_model=0
check_restart=0
tags_response=""
prompt_response=""

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase5-ollama-health-check.sh [options]

Options:
  --output-dir <path>     Report output directory (default: ./reports)
  --base-url <url>        Ollama base URL (default: http://127.0.0.1:11434)
  --port <port>           Inference listener port (default: 11434)
  --container-name <name> Container name (default: ollama)
  --check-model           Run representative prompt test
  --model <name>          Model name for representative prompt
  --check-restart         Restart container and verify endpoint/model persistence
  -h, --help              Show this help
EOF
}

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    exit 1
}

require_command() {
    local command_name="$1"
    if ! command -v "$command_name" >/dev/null 2>&1; then
        fail "Required command not found: $command_name"
    fi
}

run_tags_check() {
    if ! tags_response="$(curl -fsS "$base_url/api/tags")"; then
        tags_response=""
        printf 'FAIL: health endpoint request failed (%s/api/tags)\n' "$base_url"
        failed=1
    else
        printf 'Health endpoint response:\n%s\n' "$tags_response"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --output-dir)
        [[ $# -ge 2 ]] || fail "Missing value for --output-dir"
        output_dir="$2"
        shift 2
        ;;
    --base-url)
        [[ $# -ge 2 ]] || fail "Missing value for --base-url"
        base_url="$2"
        shift 2
        ;;
    --port)
        [[ $# -ge 2 ]] || fail "Missing value for --port"
        port="$2"
        shift 2
        ;;
    --container-name)
        [[ $# -ge 2 ]] || fail "Missing value for --container-name"
        container_name="$2"
        shift 2
        ;;
    --check-model)
        check_model=1
        shift
        ;;
    --model)
        [[ $# -ge 2 ]] || fail "Missing value for --model"
        model_name="$2"
        shift 2
        ;;
    --check-restart)
        check_restart=1
        shift
        ;;
    -h|--help)
        usage
        exit 0
        ;;
    *)
        fail "Unknown argument: $1"
        ;;
    esac
done

if [[ "$check_model" -eq 1 && -z "$model_name" ]]; then
    fail "--model is required when --check-model is set"
fi

for command_name in curl date docker grep mkdir ss tee; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase5-ollama-health-check-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

failed=0

printf '=== Phase 5 Ollama health check ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Base URL: %s\n' "$base_url"
printf 'Port: %s\n' "$port"
printf 'Container name: %s\n' "$container_name"

printf '\n=== Container state ===\n'
if ! docker ps --format '{{.Names}}' | grep -Fx "$container_name" >/dev/null; then
    printf 'FAIL: container %s is not running\n' "$container_name"
    failed=1
else
    printf 'Container %s is running\n' "$container_name"
fi

printf '\n=== Endpoint health check ===\n'
run_tags_check

printf '\n=== Bind-address check ===\n'
if ! ss_output="$(ss -ltn "sport = :$port" 2>&1)"; then
    printf '%s\n' "$ss_output"
    printf 'FAIL: unable to inspect listening socket on port %s\n' "$port"
    failed=1
else
    printf '%s\n' "$ss_output"
    if printf '%s\n' "$ss_output" | grep -Eq "(0\\.0\\.0\\.0|\\[::\\]):$port"; then
        printf 'FAIL: service is exposed publicly on port %s\n' "$port"
        failed=1
    fi
fi

printf '\n=== GPU device visibility check ===\n'
if ! docker exec "$container_name" sh -c 'test -c /dev/nvidia0 || test -c /dev/nvidiactl'; then
    printf 'FAIL: NVIDIA device node not visible inside container\n'
    failed=1
else
    printf 'NVIDIA device node is visible inside container\n'
fi

if [[ "$check_model" -eq 1 ]]; then
    printf '\n=== Representative prompt test ===\n'
    prompt_response=""
    prompt_response="$(curl -fsS "$base_url/api/generate" \
        -H 'Content-Type: application/json' \
        -d "{\"model\":\"$model_name\",\"prompt\":\"Return OK in one short line.\",\"stream\":false}" 2>&1)" || {
        printf '%s\n' "$prompt_response"
        printf 'FAIL: representative prompt request failed\n'
        failed=1
    }

    if [[ "$failed" -eq 0 ]]; then
        printf '%s\n' "$prompt_response"
        if ! printf '%s\n' "$prompt_response" | grep -q '"response"'; then
            printf 'FAIL: representative prompt response missing expected field\n'
            failed=1
        fi
    fi
fi

if [[ "$check_restart" -eq 1 ]]; then
    printf '\n=== Restart persistence check ===\n'
    if ! docker restart "$container_name"; then
        printf 'FAIL: failed to restart container %s\n' "$container_name"
        failed=1
    else
        run_tags_check
        if [[ "$check_model" -eq 1 ]]; then
            if ! printf '%s\n' "$tags_response" | grep -q "\"$model_name\""; then
                printf 'FAIL: model %s not found after restart\n' "$model_name"
                failed=1
            fi
        fi
    fi
fi

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 5 Ollama health checks did not pass.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 5 Ollama health checks passed.\n'
printf 'Report written to %s\n' "$report"
