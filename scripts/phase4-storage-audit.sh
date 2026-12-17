#!/usr/bin/env bash
set -Eeuo pipefail

output_dir="./reports"
srv_root="/srv"
service_user=""
service_group=""

usage() {
    cat <<'EOF'
Usage:
  ./scripts/phase4-storage-audit.sh \
    --service-user <user> \
    [--service-group <group>] \
    [--srv-root /srv] \
    [--output-dir ./reports]

Description:
  Read-only Phase 4 storage layout audit for ownership, permissions, and
  separation checks.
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

check_path_state() {
    local path="$1"
    local expected_mode="$2"
    local expected_owner="$3"
    local expected_group="$4"

    if [[ ! -d "$path" ]]; then
        printf 'FAIL: missing directory %s\n' "$path"
        failed=1
        return
    fi

    actual_mode="$(stat -c '%a' "$path")"
    actual_owner="$(stat -c '%U' "$path")"
    actual_group="$(stat -c '%G' "$path")"

    printf '%s -> mode=%s owner=%s group=%s\n' "$path" "$actual_mode" "$actual_owner" "$actual_group"

    if [[ "$actual_mode" != "$expected_mode" ]]; then
        printf 'FAIL: mode mismatch for %s (expected %s)\n' "$path" "$expected_mode"
        failed=1
    fi

    if [[ "$actual_owner" != "$expected_owner" ]]; then
        printf 'FAIL: owner mismatch for %s (expected %s)\n' "$path" "$expected_owner"
        failed=1
    fi

    if [[ "$actual_group" != "$expected_group" ]]; then
        printf 'FAIL: group mismatch for %s (expected %s)\n' "$path" "$expected_group"
        failed=1
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --service-user)
        [[ $# -ge 2 ]] || fail "Missing value for --service-user"
        service_user="$2"
        shift 2
        ;;
    --service-group)
        [[ $# -ge 2 ]] || fail "Missing value for --service-group"
        service_group="$2"
        shift 2
        ;;
    --srv-root)
        [[ $# -ge 2 ]] || fail "Missing value for --srv-root"
        srv_root="$2"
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

[[ -n "$service_user" ]] || fail "--service-user is required"
if [[ -z "$service_group" ]]; then
    service_group="$service_user"
fi

for command_name in date find findmnt getent grep id mkdir stat tee tr; do
    require_command "$command_name"
done

id "$service_user" >/dev/null 2>&1 || fail "Service user does not exist: $service_user"
if ! getent group "$service_group" >/dev/null 2>&1; then
    fail "Service group does not exist: $service_group"
fi
if ! id -nG "$service_user" | tr ' ' '\n' | grep -Fx "$service_group" >/dev/null; then
    fail "Service user $service_user is not a member of group $service_group"
fi

mkdir -p "$output_dir"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
report="$output_dir/phase4-storage-audit-${timestamp}.txt"

exec > >(tee "$report")
exec 2>&1

failed=0

printf '=== Phase 4 storage audit ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Service user: %s\n' "$service_user"
printf 'Service group: %s\n' "$service_group"
printf 'srv root: %s\n' "$srv_root"

printf '\n=== Mount context ===\n'
findmnt "$srv_root"
srv_fstype="$(findmnt -nro FSTYPE -M "$srv_root" 2>/dev/null)"
printf 'srv fstype: %s\n' "${srv_fstype:-<unknown>}"
if [[ "$srv_fstype" == "ntfs" || "$srv_fstype" == "ntfs3" ]]; then
    printf 'FAIL: %s is mounted on NTFS; Phase 4 must not depend on Windows mount\n' "$srv_root"
    failed=1
fi

printf '\n=== Ownership and mode checks ===\n'
check_path_state "$srv_root" "755" "root" "root"
check_path_state "$srv_root/ai" "2750" "root" "$service_group"
check_path_state "$srv_root/ai/models" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/models/qwen4" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/models/qwen4/strata" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/models/qwen4/gguf" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/models/vision" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/models/audio" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/models/image" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/inference" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/inference/strata" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/inference/llamacpp" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/inference/hermes" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/inference/cache" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/ai/secrets" "700" "$service_user" "$service_group"
check_path_state "$srv_root/ai/metrics" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/projects" "2770" "$service_user" "$service_group"
check_path_state "$srv_root/containers" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/containers/llamacpp" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/containers/monitoring" "2750" "$service_user" "$service_group"
check_path_state "$srv_root/backups" "750" "root" "root"
check_path_state "$srv_root/shared" "2770" "$service_user" "$service_group"

printf '\n=== World-writable directory scan ===\n'
world_writable_paths=""
for scan_root in \
    "$srv_root/ai" \
    "$srv_root/projects" \
    "$srv_root/containers" \
    "$srv_root/shared"; do
    if [[ -d "$scan_root" ]]; then
        scan_output="$(find "$scan_root" -xdev -type d -perm -0002 -print)"
        if [[ -n "$scan_output" ]]; then
            world_writable_paths+="${scan_output}"$'\n'
        fi
    fi
done
if [[ -n "$world_writable_paths" ]]; then
    printf 'FAIL: world-writable directories detected\n'
    printf '%s' "$world_writable_paths"
    failed=1
else
    printf 'No world-writable directories detected in service-owned trees\n'
fi

printf '\n=== Backup/data separation check ===\n'
if [[ "$srv_root/backups" == "$srv_root/containers"* ]]; then
    printf 'FAIL: backup path overlaps container data path\n'
    failed=1
else
    printf 'Backup path is outside container data path\n'
fi

if [[ "$failed" -ne 0 ]]; then
    printf '\nFAIL: Phase 4 storage audit did not pass.\n'
    printf 'Report written to %s\n' "$report"
    exit 1
fi

printf '\nPASS: Phase 4 storage audit passed.\n'
printf 'Report written to %s\n' "$report"
