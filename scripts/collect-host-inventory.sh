#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="${1:-./reports}"

require_command() {
    if ! command -v "$1" >/dev/null 2>&1; then
        printf 'Required command not found: %s\n' "$1" >&2
        exit 1
    fi
}

for command_name in uname lscpu free lsblk findmnt ip systemctl df; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/host-inventory-${timestamp}.txt"

{
    printf '=== Timestamp (UTC) ===\n'
    date -u --iso-8601=seconds

    printf '\n=== Host ===\n'
    hostname
    uname -a
    lsb_release -a 2>/dev/null || true
    cat /etc/os-release 2>/dev/null || true

    printf '\n=== CPU ===\n'
    lscpu

    printf '\n=== Memory ===\n'
    free -h

    printf '\n=== Block devices ===\n'
    lsblk -o NAME,PATH,MODEL,SERIAL,SIZE,TYPE,FSTYPE,UUID,LABEL,MOUNTPOINTS

    printf '\n=== Mounts ===\n'
    findmnt -rno SOURCE,TARGET,FSTYPE,OPTIONS

    printf '\n=== Filesystems ===\n'
    df -hT

    printf '\n=== Network ===\n'
    ip -brief address
    ip route

    printf '\n=== EFI ===\n'
    if command -v efibootmgr >/dev/null 2>&1; then
        efibootmgr -v
    else
        printf 'efibootmgr is not installed\n'
    fi

    printf '\n=== NVIDIA ===\n'
    if command -v nvidia-smi >/dev/null 2>&1; then
        nvidia-smi
    else
        printf 'nvidia-smi is not installed\n'
    fi

    printf '\n=== Docker ===\n'
    if command -v docker >/dev/null 2>&1; then
        docker version 2>&1 || true
        docker compose version 2>&1 || true
    else
        printf 'docker is not installed\n'
    fi

    printf '\n=== SSH ===\n'
    systemctl status ssh --no-pager 2>&1 || true

    printf '\n=== UFW ===\n'
    if command -v ufw >/dev/null 2>&1; then
        ufw status verbose 2>&1 || true
    else
        printf 'ufw is not installed\n'
    fi
} >"$report"

printf 'Inventory written to %s\n' "$report"
