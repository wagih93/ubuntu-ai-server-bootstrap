#!/usr/bin/env bash
set -Eeuo pipefail

confirm_token_required="I_UNDERSTAND_PHASE1_HOST_CHANGES"
confirm_token=""

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
template_path="$repo_root/templates/phase1/ssh/60-ai-server-hardening.conf"
backup_dir=""

usage() {
    cat <<'EOF'
Usage:
  sudo ./scripts/phase1-apply-ssh-template.sh \
    --confirm I_UNDERSTAND_PHASE1_HOST_CHANGES \
    [--template /path/to/60-ai-server-hardening.conf] \
    [--backup-dir /var/backups/ubuntu-ai-server-bootstrap/phase1-ssh-<timestamp>]

Description:
  Backs up SSH configuration, installs the Phase 1 hardening drop-in, validates
  syntax with sshd -t, then reloads SSH.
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
        fail "Run as root (for example: sudo ./scripts/phase1-apply-ssh-template.sh ...)"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --confirm)
        [[ $# -ge 2 ]] || fail "Missing value for --confirm"
        confirm_token="$2"
        shift 2
        ;;
    --template)
        [[ $# -ge 2 ]] || fail "Missing value for --template"
        template_path="$2"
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
for command_name in cp date install mkdir rm sshd systemctl tee; do
    require_command "$command_name"
done

[[ -f "$template_path" ]] || fail "Template file not found: $template_path"

timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
if [[ -z "$backup_dir" ]]; then
    backup_dir="/var/backups/ubuntu-ai-server-bootstrap/phase1-ssh-${timestamp}"
fi

mkdir -p "$backup_dir"
exec > >(tee "$backup_dir/phase1-ssh-apply.log")
exec 2>&1

printf '=== Phase 1 SSH template apply ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Template: %s\n' "$template_path"
printf 'Backup directory: %s\n' "$backup_dir"
printf 'Keep this SSH session open and verify a second SSH session before disconnecting.\n'

cp -a /etc/ssh/sshd_config "$backup_dir/sshd_config"
if [[ -d /etc/ssh/sshd_config.d ]]; then
    cp -a /etc/ssh/sshd_config.d "$backup_dir/sshd_config.d"
else
    mkdir -p "$backup_dir/sshd_config.d"
fi

install -d -m 755 /etc/ssh/sshd_config.d
install -m 644 "$template_path" /etc/ssh/sshd_config.d/60-ai-server-hardening.conf

if ! sshd -t -f /etc/ssh/sshd_config; then
    printf 'SSHD validation failed. Restoring previous SSH configuration.\n'
    cp -a "$backup_dir/sshd_config" /etc/ssh/sshd_config
    rm -rf /etc/ssh/sshd_config.d
    cp -a "$backup_dir/sshd_config.d" /etc/ssh/sshd_config.d
    fail "Restored backup after sshd validation failure"
fi

systemctl reload ssh
ssh_state="$(systemctl is-active ssh 2>&1 || true)"
if [[ "$ssh_state" != "active" ]]; then
    fail "SSH service is not active after reload (current: $ssh_state)"
fi

printf '\nApplied SSH hardening template and reloaded SSH successfully.\n'
printf 'Rollback commands:\n'
printf '  sudo cp -a %q /etc/ssh/sshd_config\n' "$backup_dir/sshd_config"
printf '  sudo rm -rf /etc/ssh/sshd_config.d\n'
printf '  sudo cp -a %q /etc/ssh/sshd_config.d\n' "$backup_dir/sshd_config.d"
printf '  sudo sshd -t -f /etc/ssh/sshd_config\n'
printf '  sudo systemctl reload ssh\n'
