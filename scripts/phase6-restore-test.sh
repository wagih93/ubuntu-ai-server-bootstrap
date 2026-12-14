#!/usr/bin/env bash
set -Eeuo pipefail

confirm_token_required="I_UNDERSTAND_PHASE6_HOST_CHANGES"
confirm_token=""
backup_archive=""
restore_dir=""
expected_path=""

usage() {
    cat <<'EOF'
Usage:
  sudo ./scripts/phase6-restore-test.sh \
    --confirm I_UNDERSTAND_PHASE6_HOST_CHANGES \
    --backup-archive /srv/backups/<backup-file>.tar.zst \
    [--restore-dir /srv/backups/restore-test-<timestamp>] \
    [--expected-path <path-relative-to-restore-dir>]

Description:
  Restores a backup archive into an isolated test location for Phase 6 recovery
  verification. This script writes files and must be reviewed before execution.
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
        fail "Run as root (for example: sudo ./scripts/phase6-restore-test.sh ...)"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --confirm)
        [[ $# -ge 2 ]] || fail "Missing value for --confirm"
        confirm_token="$2"
        shift 2
        ;;
    --backup-archive)
        [[ $# -ge 2 ]] || fail "Missing value for --backup-archive"
        backup_archive="$2"
        shift 2
        ;;
    --restore-dir)
        [[ $# -ge 2 ]] || fail "Missing value for --restore-dir"
        restore_dir="$2"
        shift 2
        ;;
    --expected-path)
        [[ $# -ge 2 ]] || fail "Missing value for --expected-path"
        expected_path="$2"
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
[[ -n "$backup_archive" ]] || fail "--backup-archive is required"

require_root
for command_name in date find mkdir tar tee; do
    require_command "$command_name"
done

[[ -f "$backup_archive" ]] || fail "Backup archive not found: $backup_archive"

timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
if [[ -z "$restore_dir" ]]; then
    restore_dir="/srv/backups/restore-test-${timestamp}"
fi

if [[ "$restore_dir" != /srv/backups/* ]]; then
    fail "--restore-dir must be under /srv/backups for isolated restore testing"
fi

if [[ -e "$restore_dir" ]]; then
    fail "Restore directory already exists: $restore_dir"
fi

mkdir -p "$restore_dir"
log_file="$restore_dir/phase6-restore-test.log"
exec > >(tee "$log_file")
exec 2>&1

printf '=== Phase 6 restore test ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Backup archive: %s\n' "$backup_archive"
printf 'Restore directory: %s\n' "$restore_dir"

printf '\nExtracting archive...\n'
case "$backup_archive" in
*.tar.zst|*.tzst)
    tar --zstd -xf "$backup_archive" -C "$restore_dir"
    ;;
*.tar.gz|*.tgz)
    tar -xzf "$backup_archive" -C "$restore_dir"
    ;;
*.tar)
    tar -xf "$backup_archive" -C "$restore_dir"
    ;;
*)
    fail "Unsupported archive format: $backup_archive"
    ;;
esac

printf '\nRestore tree (top two levels):\n'
find "$restore_dir" -maxdepth 2 -mindepth 1 -print

if [[ -n "$expected_path" ]]; then
    if [[ ! -e "$restore_dir/$expected_path" ]]; then
        fail "Expected restored path missing: $expected_path"
    fi
    printf 'Verified expected path: %s\n' "$expected_path"
fi

printf '\nPASS: Phase 6 restore test completed in isolated location.\n'
printf 'Restore log: %s\n' "$log_file"
