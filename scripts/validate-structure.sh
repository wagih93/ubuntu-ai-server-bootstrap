#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
required_files=(
    ".env.example"
    ".github/copilot-instructions.md"
    "README.md"
    "docs/ARCHITECTURE.md"
    "docs/INSTALL-CHECKLIST.md"
    "docs/IMPLEMENTATION_PLAN.md"
    "docs/COPILOT_PROMPTS.md"
    "scripts/collect-host-inventory.sh"
)

failed=0
for relative_path in "${required_files[@]}"; do
    if [[ -f "$root/$relative_path" ]]; then
        printf 'OK  %s\n' "$relative_path"
    else
        printf 'MISS %s\n' "$relative_path" >&2
        failed=1
    fi
done

if git -C "$root" status --short --ignored | grep -E '^[?!][?!]? .*\.env($| )' >/dev/null; then
    printf 'ERROR: a populated .env file appears in repository status\n' >&2
    failed=1
fi

if [[ "$failed" -ne 0 ]]; then
    exit 1
fi

printf 'Repository structure is valid.\n'
