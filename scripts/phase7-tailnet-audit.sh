#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"
tailscale_interface="tailscale0"
ssh_port="22"
inference_port="8080"

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase7-tailnet-audit.sh [options]

Options:
  --output-dir <path>          Report output directory (default: ./reports)
  --tailscale-interface <if>   Tailscale interface (default: tailscale0)
  --ssh-port <port>            SSH port (default: 22)
  --inference-port <port>      Inference port (default: 8080)
  -h, --help                   Show this help

Description:
  Read-only Phase 7 audit for Tailscale access posture, UFW policy, private
  service exposure, and tracked secret-file checks.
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
    --tailscale-interface)
        [[ $# -ge 2 ]] || fail "Missing value for --tailscale-interface"
        tailscale_interface="$2"
        shift 2
        ;;
    --ssh-port)
        [[ $# -ge 2 ]] || fail "Missing value for --ssh-port"
        ssh_port="$2"
        shift 2
        ;;
    --inference-port)
        [[ $# -ge 2 ]] || fail "Missing value for --inference-port"
        inference_port="$2"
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

for command_name in date git grep ip mkdir ss systemctl tailscale tee ufw; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase7-tailnet-audit-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

failed=0

printf '=== Phase 7 tailnet hardening audit ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Tailscale interface: %s\n' "$tailscale_interface"
printf 'SSH port: %s\n' "$ssh_port"
printf 'Inference port: %s\n' "$inference_port"

printf '\n=== Tailscale daemon state ===\n'
if ! tailscaled_state="$(systemctl is-active tailscaled 2>&1)"; then
    printf 'tailscaled: %s\n' "$tailscaled_state"
    printf 'FAIL: tailscaled service is not active\n'
    failed=1
elif [[ "$tailscaled_state" != "active" ]]; then
    printf 'tailscaled: %s\n' "$tailscaled_state"
    printf 'FAIL: tailscaled service is not active\n'
    failed=1
else
    printf 'tailscaled: %s\n' "$tailscaled_state"
fi

printf '\n=== Tailscale status ===\n'
if ! tailscale status; then
    printf 'FAIL: tailscale status failed\n'
    failed=1
fi

printf '\n=== Tailscale interface ===\n'
if ! ip -brief address show "$tailscale_interface"; then
    printf 'FAIL: tailscale interface not available\n'
    failed=1
fi

printf '\n=== UFW rules ===\n'
if ! ufw_output="$(ufw status verbose 2>&1)"; then
    printf '%s\n' "$ufw_output"
    printf 'FAIL: unable to read UFW status\n'
    failed=1
else
    printf '%s\n' "$ufw_output"
    if ! printf '%s\n' "$ufw_output" | grep -q "$tailscale_interface"; then
        printf 'FAIL: no UFW rule references %s\n' "$tailscale_interface"
        failed=1
    fi
    if ! printf '%s\n' "$ufw_output" | grep -q 'tailscale-inference'; then
        printf 'FAIL: no private Tailscale inference rule found\n'
        failed=1
    fi
    if printf '%s\n' "$ufw_output" | grep -Eq \
        "^(OpenSSH|${ssh_port}/tcp|${inference_port}/tcp)[[:space:]]+ALLOW IN[[:space:]]+Anywhere"; then
        printf 'FAIL: unrestricted SSH or inference allow remains in UFW\n'
        failed=1
    fi
fi

printf '\n=== Sensitive port exposure check ===\n'
if ! ss_output="$(ss -ltn 2>&1)"; then
    printf '%s\n' "$ss_output"
    printf 'FAIL: unable to inspect listening sockets\n'
    failed=1
else
    printf '%s\n' "$ss_output"
    if printf '%s\n' "$ss_output" | grep -Eq "(0\\.0\\.0\\.0|\\[::\\]):$inference_port"; then
        printf 'FAIL: inference port %s is publicly exposed\n' "$inference_port"
        failed=1
    fi
fi

printf '\n=== Git secret-file tracking check ===\n'
tracked_secret_files="$(git ls-files | grep -E '(^|/)\\.env($|\\.)|\\.pem$|\\.key$|id_ed25519' || true)"
if [[ -n "$tracked_secret_files" ]]; then
    printf 'FAIL: potentially sensitive files tracked in git\n'
    printf '%s\n' "$tracked_secret_files"
    failed=1
else
    printf 'No sensitive file patterns detected in tracked files\n'
fi

printf '\n=== Router forwarding reminder ===\n'
printf 'Manual check required: verify router has no forwarded SSH, Docker, database, or inference ports.\n'

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 7 tailnet audit did not pass.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 7 tailnet audit passed (excluding manual router check).\n'
printf 'Report written to %s\n' "$report"
