#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"
expected_ubuntu_model=""
expected_windows_model=""

usage() {
    cat <<'EOF'
Usage:
  ./scripts/verify-phase0-install.sh \
    --ubuntu-disk-model "<expected-substring>" \
    --windows-disk-model "<expected-substring>" \
    [--output-dir ./reports]

Description:
  Read-only Phase 0 verification for independent Ubuntu installation.
  The script confirms that /, /boot/efi, and /srv mount from the expected Ubuntu
  disk model and do not resolve to the Windows disk model.

Notes:
  - This script does not install packages or modify host configuration.
  - Disk model values must be confirmed from host inventory output first.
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
    --ubuntu-disk-model)
        [[ $# -ge 2 ]] || fail "Missing value for --ubuntu-disk-model"
        expected_ubuntu_model="$2"
        shift 2
        ;;
    --windows-disk-model)
        [[ $# -ge 2 ]] || fail "Missing value for --windows-disk-model"
        expected_windows_model="$2"
        shift 2
        ;;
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

[[ -n "$expected_ubuntu_model" ]] || fail "--ubuntu-disk-model is required"
[[ -n "$expected_windows_model" ]] || fail "--windows-disk-model is required"

for command_name in date efibootmgr findmnt lsblk readlink sed systemctl tee; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase0-independent-install-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

resolve_mount_source() {
    local mountpoint="$1"
    local source=""

    source="$(findmnt -nro SOURCE -M "$mountpoint" 2>/dev/null || true)"
    [[ -n "$source" ]] || fail "Mount point $mountpoint is not mounted"

    if [[ "$source" != /dev/* ]]; then
        fail "$mountpoint resolves to non-block source '$source'"
    fi

    source="$(readlink -f "$source")"
    [[ -b "$source" ]] || fail "$mountpoint source '$source' is not a block device"

    printf '%s\n' "$source"
}

resolve_parent_disk() {
    local device="$1"
    local current_name=""
    local current_path=""
    local device_type=""
    local parent_name=""

    current_path="$(readlink -f "$device")"
    current_name="${current_path##*/}"

    while true; do
        device_type="$(lsblk -dnro TYPE "/dev/$current_name" 2>/dev/null || true)"
        [[ -n "$device_type" ]] || fail "Unable to resolve block type for /dev/$current_name"

        if [[ "$device_type" == "disk" ]]; then
            printf '/dev/%s\n' "$current_name"
            return 0
        fi

        parent_name="$(lsblk -dnro PKNAME "/dev/$current_name" 2>/dev/null || true)"
        [[ -n "$parent_name" ]] || fail "Unable to resolve parent disk for /dev/$current_name"
        current_name="$parent_name"
    done
}

disk_attribute() {
    local disk_path="$1"
    local column="$2"
    local value=""

    value="$(lsblk -dnro "$column" "$disk_path" 2>/dev/null | sed 's/[[:space:]]\+$//')"
    printf '%s\n' "$value"
}

verify_mountpoint_disk() {
    local mountpoint="$1"
    local source=""
    local disk=""
    local model=""
    local serial=""
    local uuid=""

    source="$(resolve_mount_source "$mountpoint")"
    disk="$(resolve_parent_disk "$source")"
    model="$(disk_attribute "$disk" MODEL)"
    serial="$(disk_attribute "$disk" SERIAL)"
    uuid="$(lsblk -dnro UUID "$source" 2>/dev/null | sed 's/[[:space:]]\+$//' || true)"

    [[ -n "$model" ]] || fail "Empty disk model for $disk ($mountpoint)"

    printf '\n[%s]\n' "$mountpoint"
    printf 'source: %s\n' "$source"
    printf 'parent disk: %s\n' "$disk"
    printf 'model: %s\n' "$model"
    printf 'serial: %s\n' "${serial:-<empty>}"
    printf 'source uuid: %s\n' "${uuid:-<empty>}"

    if [[ "$model" != *"$expected_ubuntu_model"* ]]; then
        fail "$mountpoint is on model '$model'; expected substring '$expected_ubuntu_model'"
    fi

    if [[ "$model" == *"$expected_windows_model"* ]]; then
        fail "$mountpoint resolves to Windows model '$model' (matched '$expected_windows_model')"
    fi
}

printf '=== Phase 0 independent installation verification ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Expected Ubuntu model substring: %s\n' "$expected_ubuntu_model"
printf 'Expected Windows model substring: %s\n' "$expected_windows_model"

verify_mountpoint_disk "/"
verify_mountpoint_disk "/boot/efi"
verify_mountpoint_disk "/srv"

printf '\n=== Acceptance checks ===\n'
findmnt /
findmnt /boot/efi
findmnt /srv

printf '\n=== efibootmgr -v ===\n'
efibootmgr -v

printf '\n=== SSH state ===\n'
ssh_state="$(systemctl is-active ssh 2>&1 || true)"
printf '%s\n' "$ssh_state"
if [[ "$ssh_state" != "active" ]]; then
    fail "SSH service is not active"
fi

printf '\nPASS: /, /boot/efi, and /srv resolve to the expected Ubuntu disk model.\n'
printf 'Report written to %s\n' "$report"
