#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase6-health-snapshot.sh [--output-dir ./reports]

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
    -h|--help)
        usage
        exit 0
        ;;
    *)
        fail "Unknown argument: $1"
        ;;
    esac
done

for command_name in date df findmnt free mkdir systemctl tee uptime; do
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
    docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}\t{{.Ports}}'
else
    printf 'docker command not found\n'
    failed=1
fi

printf '\n=== GPU state ===\n'
if command -v nvidia-smi >/dev/null 2>&1; then
    nvidia-smi
    nvidia-smi --query-gpu=name,temperature.gpu,utilization.gpu,memory.used,memory.total --format=csv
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

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 6 monitoring snapshot detected failures.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 6 monitoring snapshot completed.\n'
printf 'Report written to %s\n' "$report"
