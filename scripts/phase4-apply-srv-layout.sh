#!/usr/bin/env bash
set -Eeuo pipefail

confirm_token_required="I_UNDERSTAND_PHASE4_HOST_CHANGES"
confirm_token=""
service_user=""
service_group=""
srv_root="/srv"
backup_dir=""

usage() {
    cat <<'EOF'
Usage:
  sudo ./scripts/phase4-apply-srv-layout.sh \
    --confirm I_UNDERSTAND_PHASE4_HOST_CHANGES \
    --service-user <user> \
    [--service-group <group>] \
    [--srv-root /srv] \
    [--backup-dir /var/backups/ubuntu-ai-server-bootstrap/phase4-srv-<timestamp>]

Description:
  Applies the Phase 4 /srv directory layout with explicit ownership and modes.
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
        fail "Run as root (for example: sudo ./scripts/phase4-apply-srv-layout.sh ...)"
    fi
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --confirm)
        [[ $# -ge 2 ]] || fail "Missing value for --confirm"
        confirm_token="$2"
        shift 2
        ;;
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
[[ -n "$service_user" ]] || fail "--service-user is required"

if [[ -z "$service_group" ]]; then
    service_group="$service_user"
fi

require_root
for command_name in chmod date find getent grep id install mkdir stat tee tr; do
    require_command "$command_name"
done

id "$service_user" >/dev/null 2>&1 || fail "Service user does not exist: $service_user"
getent group "$service_group" >/dev/null 2>&1 || fail "Service group does not exist: $service_group"
if ! id -nG "$service_user" | tr ' ' '\n' | grep -Fx "$service_group" >/dev/null; then
    fail "Service user $service_user is not a member of group $service_group"
fi

timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
if [[ -z "$backup_dir" ]]; then
    backup_dir="/var/backups/ubuntu-ai-server-bootstrap/phase4-srv-${timestamp}"
fi

mkdir -p "$backup_dir"
manifest_path="$backup_dir/srv-layout-before.tsv"
rollback_script="$backup_dir/rollback-phase4-srv-layout.sh"

exec > >(tee "$backup_dir/phase4-apply.log")
exec 2>&1

printf '=== Phase 4 /srv layout apply ===\n'
printf 'Timestamp (UTC): %s\n' "$(date -u --iso-8601=seconds)"
printf 'Service user: %s\n' "$service_user"
printf 'Service group: %s\n' "$service_group"
printf 'srv root: %s\n' "$srv_root"
printf 'Backup directory: %s\n' "$backup_dir"

targets=(
    "$srv_root"
    "$srv_root/ai"
    "$srv_root/ai/models"
    "$srv_root/ai/models/qwen4"
    "$srv_root/ai/models/qwen4/strata"
    "$srv_root/ai/models/qwen4/gguf"
    "$srv_root/ai/models/vision"
    "$srv_root/ai/models/audio"
    "$srv_root/ai/models/image"
    "$srv_root/ai/inference"
    "$srv_root/ai/inference/strata"
    "$srv_root/ai/inference/llamacpp"
    "$srv_root/ai/inference/hermes"
    "$srv_root/ai/inference/cache"
    "$srv_root/ai/secrets"
    "$srv_root/ai/metrics"
    "$srv_root/projects"
    "$srv_root/containers"
    "$srv_root/containers/llamacpp"
    "$srv_root/containers/monitoring"
    "$srv_root/backups"
    "$srv_root/shared"
)

: >"$manifest_path"
for path in "${targets[@]}"; do
    if [[ -e "$path" ]]; then
        printf 'existing\t%s\t%s\t%s\t%s\n' \
            "$path" \
            "$(stat -c '%a' "$path")" \
            "$(stat -c '%U' "$path")" \
            "$(stat -c '%G' "$path")" \
            >>"$manifest_path"
    else
        printf 'missing\t%s\t-\t-\t-\n' "$path" >>"$manifest_path"
    fi
done

install -d -m 0755 -o root -g root "$srv_root"
install -d -m 2750 -o root -g "$service_group" "$srv_root/ai"
install -d -m 2750 -o "$service_user" -g "$service_group" "$srv_root/ai/models"
for path in \
    "$srv_root/ai/models/qwen4" \
    "$srv_root/ai/models/qwen4/strata" \
    "$srv_root/ai/models/qwen4/gguf" \
    "$srv_root/ai/models/vision" \
    "$srv_root/ai/models/audio" \
    "$srv_root/ai/models/image"; do
    install -d -m 2750 -o "$service_user" -g "$service_group" "$path"
done
install -d -m 2750 -o "$service_user" -g "$service_group" "$srv_root/ai/inference"
for path in \
    "$srv_root/ai/inference/strata" \
    "$srv_root/ai/inference/llamacpp" \
    "$srv_root/ai/inference/hermes" \
    "$srv_root/ai/inference/cache"; do
    install -d -m 2750 -o "$service_user" -g "$service_group" "$path"
done
install -d -m 0700 -o "$service_user" -g "$service_group" "$srv_root/ai/secrets"
install -d -m 2750 -o "$service_user" -g "$service_group" "$srv_root/ai/metrics"
install -d -m 2770 -o "$service_user" -g "$service_group" "$srv_root/projects"
install -d -m 2750 -o "$service_user" -g "$service_group" "$srv_root/containers"
install -d -m 2750 -o "$service_user" -g "$service_group" "$srv_root/containers/llamacpp"
install -d -m 2750 -o "$service_user" -g "$service_group" "$srv_root/containers/monitoring"
install -d -m 0750 -o root -g root "$srv_root/backups"
install -d -m 2770 -o "$service_user" -g "$service_group" "$srv_root/shared"

world_writable_paths="$(find "$srv_root" -xdev -type d -perm -0002 -print)"
if [[ -n "$world_writable_paths" ]]; then
    printf 'FAIL: world-writable directories detected under %s\n' "$srv_root"
    printf '%s\n' "$world_writable_paths"
    exit 1
fi

cat >"$rollback_script" <<EOF
#!/usr/bin/env bash
set -Eeuo pipefail

manifest_path="$manifest_path"

if [[ "\${EUID:-\$(id -u)}" -ne 0 ]]; then
    printf 'ERROR: run rollback as root\n' >&2
    exit 1
fi

if [[ ! -f "\$manifest_path" ]]; then
    printf 'ERROR: manifest not found: %s\n' "\$manifest_path" >&2
    exit 1
fi

while IFS=\$'\\t' read -r state path mode owner group; do
    if [[ "\$state" == "existing" ]]; then
        if [[ -e "\$path" ]]; then
            chown "\$owner:\$group" "\$path"
            chmod "\$mode" "\$path"
            printf 'restored %s (%s %s:%s)\n' "\$path" "\$mode" "\$owner" "\$group"
        fi
    elif [[ "\$state" == "missing" ]]; then
        if [[ -d "\$path" ]]; then
            if rmdir "\$path" 2>/dev/null; then
                printf 'removed created empty directory %s\n' "\$path"
            else
                printf 'WARNING: cannot remove %s (not empty)\n' "\$path"
            fi
        fi
    fi
done <"\$manifest_path"
EOF

chmod 700 "$rollback_script"

printf '\nApplied /srv layout successfully.\n'
printf 'Manifest: %s\n' "$manifest_path"
printf 'Rollback script: %s\n' "$rollback_script"
