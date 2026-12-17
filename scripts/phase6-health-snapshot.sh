#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"
base_url="http://127.0.0.1:8080"
api_key_file=""

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase6-health-snapshot.sh [options]

Options:
  --base-url <url>       Private inference endpoint
  --api-key-file <path>  Optional bearer-token file
  --output-dir <path>    Report directory (default: ./reports)

Description:
  Read-only Phase 6 monitoring snapshot for host, container, disk, and GPU state.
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
    --api-key-file)
        [[ $# -ge 2 ]] || fail "Missing value for --api-key-file"
        api_key_file="$2"
        shift 2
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

for command_name in chmod curl date df findmnt free mkdir mktemp rm systemctl tee tr uptime; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase6-health-snapshot-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

failed=0

printf '=== Phase 6 monitoring snapshot ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"

printf '\n=== Uptime/load ===\n'
uptime

printf '\n=== Memory ===\n'
free -h

printf '\n=== Filesystem usage ===\n'
df -hT /
findmnt /srv
df -hT /srv

printf '\n=== Core service state ===\n'
ssh_state="$(systemctl is-active ssh 2>&1 || true)"
printf 'ssh: %s\n' "$ssh_state"
if [[ "$ssh_state" != "active" ]]; then
    printf 'FAIL: ssh service is not active\n'
    failed=1
fi

docker_state="$(systemctl is-active docker 2>&1 || true)"
printf 'docker: %s\n' "$docker_state"
if [[ "$docker_state" != "active" ]]; then
    printf 'FAIL: docker service is not active\n'
    failed=1
fi

printf '\n=== Docker workloads ===\n'
if command -v docker >/dev/null 2>&1; then
    if ! docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'; then
        printf 'FAIL: unable to inspect Docker workloads\n'
        failed=1
    fi
else
    printf 'docker command not found\n'
    failed=1
fi

printf '\n=== GPU state ===\n'
if command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi
    nvidia-smi \
        --query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total,power.draw \
        --format=csv
else
    printf 'nvidia-smi command not found\n'
    failed=1
fi

printf '\n=== Sensor temperatures ===\n'
if command -v sensors >/dev/null 2>&1; then
    sensors
else
    printf 'sensors command not found\n'
fi

printf '\n=== Inference runtime metrics ===\n'
curl_args=(-fsS --connect-timeout 5 --max-time 15)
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

if inference_health="$(curl "${curl_args[@]}" "$base_url/health" 2>&1)"; then
    printf 'health: %s\n' "$inference_health"
else
    printf '%s\n' "$inference_health"
    printf 'FAIL: inference health endpoint is unavailable at %s\n' "$base_url"
    failed=1
fi

if inference_metrics="$(curl "${curl_args[@]}" -H 'Accept: text/plain' "$base_url/metrics" 2>&1)"; then
    printf '%s\n' "$inference_metrics" | grep -Ei \
        'queue|running|prompt.*(token|throughput|speed)|generation|decode|ttft|latency|context|kv|cache|token.*second|power|temperature|memory' \
        | head -n 100 || printf 'WARNING: metrics endpoint returned no expected fields\n'
else
    printf '%s\n' "$inference_metrics"
    printf 'WARNING: inference metrics endpoint is unavailable at %s\n' "$base_url"
fi

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 6 monitoring snapshot detected failures.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 6 monitoring snapshot completed.\n'
printf 'Report written to %s\n' "$report"
