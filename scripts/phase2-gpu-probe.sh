#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase2-gpu-probe.sh [--output-dir ./reports]

Description:
  Read-only Phase 2 probe for NVIDIA GPU/driver readiness and secure-boot context.
  This script does not install packages or modify host configuration.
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

for command_name in date grep lspci mkdir sed tee uname; do
    require_command "$command_name"
done

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase2-gpu-probe-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

failed=0
secure_boot_enabled=0
nvidia_smi_ok=0

printf '=== Phase 2 GPU probe ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Kernel: %s\n' "$(uname -r)"

printf '\n=== OS release ===\n'
if [[ -f /etc/os-release ]]; then
    cat /etc/os-release
else
    printf 'WARNING: /etc/os-release not found\n'
fi

printf '\n=== GPU detection (lspci) ===\n'
if ! gpu_lines="$(lspci 2>&1 | grep -Ei 'nvidia|vga|3d|display')"; then
    printf 'FAIL: unable to detect GPU lines in lspci output\n'
    failed=1
else
    printf '%s\n' "$gpu_lines"
    if ! printf '%s\n' "$gpu_lines" | grep -qi nvidia; then
        printf 'FAIL: NVIDIA GPU not detected in lspci output\n'
        failed=1
    fi
fi

printf '\n=== ubuntu-drivers devices ===\n'
if command -v ubuntu-drivers >/dev/null 2>&1; then
    if ubuntu_drivers_output="$(ubuntu-drivers devices 2>&1)"; then
        printf '%s\n' "$ubuntu_drivers_output"
        recommended_line="$(printf '%s\n' "$ubuntu_drivers_output" | grep -E 'driver[[:space:]]*:[[:space:]].*recommended' | head -n 1 || true)"
        if [[ -z "$recommended_line" ]]; then
            printf 'FAIL: no recommended driver line found in ubuntu-drivers output\n'
            failed=1
        else
            recommended_package="$(printf '%s\n' "$recommended_line" | sed -E 's/.*driver[[:space:]]*:[[:space:]]*([^[:space:]]+).*/\1/')"
            printf 'Recommended package: %s\n' "$recommended_package"
        fi
    else
        printf '%s\n' "$ubuntu_drivers_output"
        printf 'FAIL: ubuntu-drivers devices failed\n'
        failed=1
    fi
else
    printf 'FAIL: ubuntu-drivers command not found\n'
    failed=1
fi

printf '\n=== nvidia-smi ===\n'
if command -v nvidia-smi >/dev/null 2>&1; then
    if nvidia_smi_output="$(nvidia-smi 2>&1)"; then
        printf '%s\n' "$nvidia_smi_output"
        nvidia_smi_ok=1
    else
        printf '%s\n' "$nvidia_smi_output"
        printf 'FAIL: nvidia-smi failed\n'
        failed=1
    fi
else
    printf 'FAIL: nvidia-smi command not found\n'
    failed=1
fi

printf '\n=== dkms status ===\n'
if command -v dkms >/dev/null 2>&1; then
    if dkms_output="$(dkms status 2>&1)"; then
        printf '%s\n' "${dkms_output:-<no dkms modules>}"
    else
        printf '%s\n' "$dkms_output"
        printf 'FAIL: dkms status failed\n'
        failed=1
    fi
else
    printf 'FAIL: dkms command not found\n'
    failed=1
fi

printf '\n=== Secure Boot state ===\n'
if command -v mokutil >/dev/null 2>&1; then
    if secure_boot_output="$(mokutil --sb-state 2>&1)"; then
        printf '%s\n' "$secure_boot_output"
        if printf '%s\n' "$secure_boot_output" | grep -qi 'enabled'; then
            secure_boot_enabled=1
        fi
    else
        printf '%s\n' "$secure_boot_output"
        printf 'FAIL: unable to read Secure Boot state via mokutil\n'
        failed=1
    fi
else
    printf 'WARNING: mokutil command not found\n'
fi

if [[ "$secure_boot_enabled" -eq 1 ]]; then
    printf '\n=== NVIDIA module signer (Secure Boot enabled) ===\n'
    if command -v modinfo >/dev/null 2>&1; then
        signer="$(modinfo -F signer nvidia 2>/dev/null || true)"
        if [[ -n "$signer" ]]; then
            printf 'nvidia module signer: %s\n' "$signer"
        else
            printf 'FAIL: nvidia module signer is empty under Secure Boot\n'
            failed=1
        fi
    else
        printf 'FAIL: modinfo command not found\n'
        failed=1
    fi
fi

if [[ "$nvidia_smi_ok" -eq 0 ]]; then
    printf 'FAIL: nvidia-smi did not complete successfully\n'
    failed=1
fi

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 2 probe checks did not pass.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 2 probe checks passed.\n'
printf 'Report written to %s\n' "$report"
