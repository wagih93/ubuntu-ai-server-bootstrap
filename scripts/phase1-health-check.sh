#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase1-health-check.sh [--output-dir ./reports]

Description:
  Read-only Phase 1 acceptance checks for SSH reachability, package state, and
  time synchronization.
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

for command_name in apt-mark date dpkg findmnt mkdir systemctl tee timedatectl; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase1-health-check-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

printf '=== Phase 1 health check ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"

failed=0

printf '\n=== Storage context ===\n'
findmnt /
findmnt /boot/efi
findmnt /srv

printf '\n=== SSH state ===\n'
if ! ssh_state="$(systemctl is-active ssh 2>&1)"; then
    printf '%s\n' "$ssh_state"
    printf 'FAIL: ssh service is not active\n'
    failed=1
elif [[ "$ssh_state" != "active" ]]; then
    printf '%s\n' "$ssh_state"
    printf 'FAIL: ssh service is not active\n'
    failed=1
else
    printf '%s\n' "$ssh_state"
fi

printf '\n=== Time synchronization ===\n'
timedatectl show --property=Timezone --property=NTPSynchronized
if ! ntp_sync="$(timedatectl show --value --property=NTPSynchronized 2>/dev/null)"; then
    printf 'FAIL: unable to read NTPSynchronized value\n'
    failed=1
elif [[ "$ntp_sync" != "yes" ]]; then
    printf 'FAIL: NTPSynchronized is not yes\n'
    failed=1
fi

printf '\n=== Package consistency ===\n'
if ! dpkg_audit_output="$(dpkg --audit 2>&1)"; then
    printf '%s\n' "$dpkg_audit_output"
    printf 'FAIL: dpkg --audit returned an error\n'
    failed=1
else
    if [[ -n "$dpkg_audit_output" ]]; then
        printf '%s\n' "$dpkg_audit_output"
        printf 'FAIL: dpkg --audit reported package issues\n'
        failed=1
    else
        printf 'dpkg --audit returned no issues\n'
    fi
fi

printf '\n=== Held packages ===\n'
apt-mark showhold

printf '\n=== UFW status ===\n'
if command -v ufw >/dev/null 2>&1; then
    ufw status verbose
else
    printf 'ufw command not found\n'
fi

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 1 health checks did not pass.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 1 health checks passed.\n'
printf 'Report written to %s\n' "$report"
