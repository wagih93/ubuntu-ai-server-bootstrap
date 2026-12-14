#!/usr/bin/env bash
set -Eeuo pipefail

confirm_token_required="I_UNDERSTAND_PHASE1_HOST_CHANGES"
confirm_token=""
timezone_value=""
backup_dir=""

usage() {
    cat <<'EOF'
Usage:
  sudo ./scripts/phase1-package-update.sh \
    --confirm I_UNDERSTAND_PHASE1_HOST_CHANGES \
    [--timezone <Area/City>] \
    [--backup-dir /var/backups/ubuntu-ai-server-bootstrap/phase1-base-<timestamp>]

Description:
  Applies Phase 1 base OS package updates and time synchronization settings.
  This script changes host state and must be reviewed before execution.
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

require_root() {
    if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
        fail "Run as root (for example: sudo ./scripts/phase1-package-update.sh ...)"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --confirm)
        [[ $# -ge 2 ]] || fail "Missing value for --confirm"
        confirm_token="$2"
        shift 2
        ;;
    --timezone)
        [[ $# -ge 2 ]] || fail "Missing value for --timezone"
        timezone_value="$2"
        shift 2
        ;;
    --backup-dir)
        [[ $# -ge 2 ]] || fail "Missing value for --backup-dir"
        backup_dir="$2"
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

[[ "$confirm_token" == "$confirm_token_required" ]] || fail "Pass --confirm $confirm_token_required"

require_root
for command_name in apt-get apt-mark date dpkg mkdir systemctl tee timedatectl; do
    require_command "$command_name"
done

ssh_state_before="$(systemctl is-active ssh 2>&1 || true)"
if [[ "$ssh_state_before" != "active" ]]; then
    fail "SSH must be active before package updates (current: $ssh_state_before)"
fi

timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
if [[ -z "$backup_dir" ]]; then
    backup_dir="/var/backups/ubuntu-ai-server-bootstrap/phase1-base-${timestamp}"
fi

mkdir -p "$backup_dir"
exec > >(tee "$backup_dir/phase1-package-update.log")
exec 2>&1

printf '=== Phase 1 package update ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Backup directory: %s\n' "$backup_dir"
printf 'SSH state before update: %s\n' "$ssh_state_before"

apt-mark showhold >"$backup_dir/apt-holds.before.txt"
dpkg --audit >"$backup_dir/dpkg-audit.before.txt"
timedatectl status >"$backup_dir/timedatectl.before.txt"

if [[ -n "$timezone_value" ]]; then
    printf '\nSetting timezone to %s\n' "$timezone_value"
    timedatectl set-timezone "$timezone_value"
fi

printf '\nEnabling NTP synchronization\n'
timedatectl set-ntp true

printf '\nRunning apt-get update\n'
apt-get update

printf '\nRunning apt-get -y upgrade\n'
apt-get -y upgrade

printf '\nRunning apt-get -y autoremove\n'
apt-get -y autoremove

apt-mark showhold >"$backup_dir/apt-holds.after.txt"
dpkg --audit >"$backup_dir/dpkg-audit.after.txt"
timedatectl status >"$backup_dir/timedatectl.after.txt"

printf '\n=== Acceptance checks ===\n'
systemctl is-active ssh
timedatectl show --property=Timezone --property=NTPSynchronized
dpkg --audit
apt-mark showhold

printf '\nCompleted Phase 1 package update.\n'
printf 'Rollback note: package upgrades are not directly reversible.\n'
printf 'Use host snapshot/backup restore if a full package rollback is required.\n'
