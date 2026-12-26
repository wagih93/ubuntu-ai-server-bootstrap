#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"
runtime="auto"
base_url="http://127.0.0.1:8080"
api_key_file=""
model=""
test_prompt=0

usage() {
    cat <<'EOF'
Usage:
  ./scripts/inference-health-check.sh [options]

Options:
  --runtime <auto|strata|llamacpp|basalt>  Runtime label (default: auto)
  --base-url <url>                   Server base URL (default: http://127.0.0.1:8080)
  --api-key-file <path>              Optional file containing the bearer token
  --model <id>                       Optional model ID for a prompt test
  --test-prompt                      Send a short generation request
  --output-dir <path>                Report directory (default: ./reports)
  -h, --help                         Show this help

Description:
  Read-only OpenAI-compatible readiness and performance check. It never logs the
  API key and never changes the model server.
EOF
}

fail() {
    printf 'ERROR: %s\n' "$1" >&2
    exit 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || fail "Required command not found: $1"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --runtime) [[ $# -ge 2 ]] || fail "Missing value for --runtime"; runtime="$2"; shift 2 ;;
    --base-url) [[ $# -ge 2 ]] || fail "Missing value for --base-url"; base_url="$2"; shift 2 ;;
    --api-key-file) [[ $# -ge 2 ]] || fail "Missing value for --api-key-file"; api_key_file="$2"; shift 2 ;;
    --model) [[ $# -ge 2 ]] || fail "Missing value for --model"; model="$2"; shift 2 ;;
    --test-prompt) test_prompt=1; shift ;;
    --output-dir) [[ $# -ge 2 ]] || fail "Missing value for --output-dir"; output_dir="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) fail "Unknown argument: $1" ;;
    esac
done

case "$runtime" in
auto|strata|llamacpp|basalt) ;;
*) fail "Runtime must be auto, strata, llamacpp, or basalt" ;;
esac

if [[ "$test_prompt" -eq 1 && -z "$model" ]]; then
    fail "--model is required with --test-prompt"
fi
if [[ -n "$model" && ! "$model" =~ ^[A-Za-z0-9._:/-]+$ ]]; then
    fail "Model contains unsupported characters"
fi
payload=""
if [[ "$test_prompt" -eq 1 ]]; then
    payload="$(printf '{"model":"%s","messages":[{"role":"user","content":"Reply with exactly: OK"}],"max_tokens":8,"stream":false}' "$model")"
fi

for command_name in chmod curl date grep mkdir mktemp rm tee tr; do
    require_command "$command_name"
done

curl_args=(-fsS --connect-timeout 5 --max-time 30)
auth_header_file=""
if [[ -n "$api_key_file" ]]; then
    [[ -f "$api_key_file" ]] || fail "API key file not found: $api_key_file"
    key="$(tr -d '\r\n' <"$api_key_file")"
    [[ -n "$key" ]] || fail "API key file is empty: $api_key_file"
    auth_header_file="$(mktemp)"
    chmod 600 "$auth_header_file"
    printf 'Authorization: Bearer %s\n' "$key" >"$auth_header_file"
    trap 'rm -f "$auth_header_file"' EXIT
    curl_args+=(-H "@$auth_header_file")
    unset key
fi

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/inference-health-check-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

failed=0
printf '=== Inference health and performance check ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Runtime: %s\n' "$runtime"
printf 'Base URL: %s\n' "$base_url"
printf 'API key: %s\n' "$([[ -n "$api_key_file" ]] && printf 'configured' || printf 'not provided')"

printf '\n=== Health ===\n'
if ! health="$(curl "${curl_args[@]}" "$base_url/health" 2>&1)"; then
    printf '%s\n' "$health"
    printf 'FAIL: health endpoint request failed\n'
    failed=1
else
    printf '%s\n' "$health"
fi

printf '\n=== Models ===\n'
if ! models="$(curl "${curl_args[@]}" "$base_url/v1/models" 2>&1)"; then
    printf '%s\n' "$models"
    printf 'FAIL: model discovery failed\n'
    failed=1
else
    printf '%s\n' "$models"
fi

if [[ -n "$api_key_file" ]]; then
    printf '\n=== API key enforcement ===\n'
    unauth_status="$(
        curl -sS -o /dev/null -w '%{http_code}' \
            --connect-timeout 5 --max-time 15 \
            "$base_url/v1/models" 2>/dev/null || true
    )"
    printf 'Unauthenticated /v1/models status: %s\n' "${unauth_status:-unknown}"
    if [[ "$unauth_status" != "401" && "$unauth_status" != "403" ]]; then
        printf 'FAIL: /v1/models is not protected by an API key\n'
        failed=1
    fi
    if [[ "$test_prompt" -eq 1 ]]; then
        unauth_generation_status="$(
            curl -sS -o /dev/null -w '%{http_code}' \
                --connect-timeout 5 --max-time 15 \
                -H 'Content-Type: application/json' \
                -d "$payload" \
                "$base_url/v1/chat/completions" 2>/dev/null || true
        )"
        printf 'Unauthenticated generation status: %s\n' "${unauth_generation_status:-unknown}"
        if [[ "$unauth_generation_status" != "401" && "$unauth_generation_status" != "403" ]]; then
            printf 'FAIL: generation is not protected by an API key\n'
            failed=1
        fi
    fi
fi

printf '\n=== Model metrics ===\n'
if metrics="$(curl "${curl_args[@]}" -H 'Accept: text/plain' "$base_url/metrics" 2>&1)"; then
    printf '%s\n' "$metrics" | grep -Ei \
        'queue|running|prompt.*(token|throughput|speed)|generation|decode|ttft|latency|context|kv|cache|token.*second|power|temperature|memory' \
        | head -n 80 || printf 'Metrics available, but no expected fields matched.\n'
else
    printf 'WARNING: metrics endpoint unavailable: %s\n' "$metrics"
fi

if [[ "$test_prompt" -eq 1 ]]; then
    printf '\n=== Short generation test ===\n'
    if ! response="$(curl "${curl_args[@]}" \
        -H 'Content-Type: application/json' \
        -d "$payload" \
        "$base_url/v1/chat/completions" 2>&1)"; then
        printf '%s\n' "$response"
        printf 'FAIL: generation test failed\n'
        failed=1
    else
        printf '%s\n' "$response"
        if ! printf '%s\n' "$response" | grep -q '"choices"'; then
            printf 'FAIL: response did not contain choices\n'
            failed=1
        fi
    fi
fi

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: inference health checks did not pass.\n'
else
    printf '\nPASS: inference health checks passed.\n'
fi
printf 'Report written to %s\n' "$report"
exit "$failed"
