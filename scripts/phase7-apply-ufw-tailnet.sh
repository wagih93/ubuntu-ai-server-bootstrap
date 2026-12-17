#!/usr/bin/env bash
set -Eeuo pipefail

confirm_token_required="I_UNDERSTAND_PHASE7_HOST_CHANGES"
confirm_token=""
tailscale_interface="tailscale0"
ssh_port="22"
inference_port="8080"
allow_lan_cidr=""
enable_ufw=0
backup_dir=""

usage() {
    cat <<'EOF'
Usage:
  sudo ./scripts/phase7-apply-ufw-tailnet.sh \
    --confirm I_UNDERSTAND_PHASE7_HOST_CHANGES \
    [--tailscale-interface tailscale0] \
    [--ssh-port 22] \
    [--inference-port 8080] \
    [--allow-lan-cidr <cidr>] \
    [--enable-ufw] \
    [--backup-dir /var/backups/ubuntu-ai-server-bootstrap/phase7-ufw-<timestamp>]

Description:
  Applies reviewed UFW policy for Tailscale-first SSH access and private inference.
  This script changes host firewall state and must be reviewed before execution.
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
        fail "Run as root (for example: sudo ./scripts/phase7-apply-ufw-tailnet.sh ...)"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --confirm)
        [[ $# -ge 2 ]] || fail "Missing value for --confirm"
        confirm_token="$2"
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
    --allow-lan-cidr)
        [[ $# -ge 2 ]] || fail "Missing value for --allow-lan-cidr"
        allow_lan_cidr="$2"
        shift 2
        ;;
    --enable-ufw)
        enable_ufw=1
        shift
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
for command_name in cp date ip mkdir tee ufw; do
    require_command "$command_name"
done

if ! ip link show "$tailscale_interface" >/dev/null 2>&1; then
    fail "Tailscale interface not found: $tailscale_interface"
fi

timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
if [[ -z "$backup_dir" ]]; then
    backup_dir="/var/backups/ubuntu-ai-server-bootstrap/phase7-ufw-${timestamp}"
fi

mkdir -p "$backup_dir"
exec > >(tee "$backup_dir/phase7-ufw-apply.log")
exec 2>&1

printf '=== Phase 7 UFW apply ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Tailscale interface: %s\n' "$tailscale_interface"
printf 'SSH port: %s\n' "$ssh_port"
printf 'Inference port: %s\n' "$inference_port"
printf 'Backup directory: %s\n' "$backup_dir"

if ufw status numbered >"$backup_dir/ufw-status-before.txt" 2>&1; then
    printf 'Captured UFW status backup: %s\n' "$backup_dir/ufw-status-before.txt"
else
    printf 'WARNING: failed to capture pre-change UFW status\n'
fi
if [[ -f /etc/ufw/user.rules ]]; then
    cp -a /etc/ufw/user.rules "$backup_dir/user.rules.before"
fi
if [[ -f /etc/ufw/user6.rules ]]; then
    cp -a /etc/ufw/user6.rules "$backup_dir/user6.rules.before"
fi

printf '\n=== Remove reviewed broad Phase 1 allows ===\n'
ufw_status_before="$(ufw status 2>&1 || true)"
if printf '%s\n' "$ufw_status_before" | grep -qE '^OpenSSH[[:space:]]+ALLOW IN[[:space:]]+Anywhere'; then
    ufw --force delete allow OpenSSH
fi
if printf '%s\n' "$ufw_status_before" | grep -qE "^${ssh_port}/tcp[[:space:]]+ALLOW IN[[:space:]]+Anywhere"; then
    ufw --force delete allow "$ssh_port/tcp"
fi
if printf '%s\n' "$ufw_status_before" | grep -qE "^${inference_port}/tcp[[:space:]]+ALLOW IN[[:space:]]+Anywhere"; then
    ufw --force delete allow "$inference_port/tcp"
fi

ufw default deny incoming
ufw default allow outgoing
ufw allow in on "$tailscale_interface" to any port "$ssh_port" proto tcp comment 'tailscale-ssh'
ufw allow in on "$tailscale_interface" to any port "$inference_port" proto tcp comment 'tailscale-inference'
if [[ -n "$allow_lan_cidr" ]]; then
    ufw allow from "$allow_lan_cidr" to any port "$ssh_port" proto tcp comment 'trusted-lan-ssh'
    ufw allow from "$allow_lan_cidr" to any port "$inference_port" proto tcp comment 'trusted-lan-inference'
fi
ufw deny "$inference_port"/tcp comment 'block-public-inference'

if [[ "$enable_ufw" -eq 1 ]]; then
    ufw --force enable
else
    printf 'UFW enable step skipped. Re-run with --enable-ufw after second SSH-session verification.\n'
fi

printf '\n=== UFW status ===\n'
ufw status verbose

printf '\nRollback guidance:\n'
if [[ -f "$backup_dir/user.rules.before" ]]; then
    printf '  sudo cp -a %q /etc/ufw/user.rules\n' "$backup_dir/user.rules.before"
fi
if [[ -f "$backup_dir/user6.rules.before" ]]; then
    printf '  sudo cp -a %q /etc/ufw/user6.rules\n' "$backup_dir/user6.rules.before"
fi
printf '  sudo ufw reload\n'
