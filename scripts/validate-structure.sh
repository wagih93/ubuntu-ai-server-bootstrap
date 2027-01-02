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
    "docs/PHASE_1_RUNBOOK.md"
    "docs/PHASE_2_RUNBOOK.md"
    "docs/PHASE_3_RUNBOOK.md"
    "docs/PHASE_4_RUNBOOK.md"
    "docs/PHASE_5_RUNBOOK.md"
    "docs/PHASE_6_RUNBOOK.md"
    "docs/PHASE_7_RUNBOOK.md"
    "docs/COPILOT_PROMPTS.md"
    "docs/QWEN4_SETUP.md"
    "docs/HERMES_CLIENT.md"
    "docs/MONITORING.md"
    "docs/PUBLIC_REPOSITORY_CHECKLIST.md"
    "scripts/collect-host-inventory.sh"
    "scripts/verify-phase0-install.sh"
    "scripts/phase1-package-update.sh"
    "scripts/phase1-apply-ssh-template.sh"
    "scripts/phase1-health-check.sh"
    "scripts/phase2-gpu-probe.sh"
    "scripts/phase3-docker-probe.sh"
    "scripts/phase4-apply-srv-layout.sh"
    "scripts/phase4-storage-audit.sh"
    "scripts/inference-health-check.sh"
    "scripts/phase6-health-snapshot.sh"
    "scripts/phase6-restore-test.sh"
    "scripts/phase7-apply-ufw-tailnet.sh"
    "scripts/phase7-tailnet-audit.sh"
    "compose/llamacpp.compose.yml"
    "compose/basalt.compose.yml"
    "docs/MODEL_PROFILES.md"
    "scripts/model.sh"
    "scripts/download-models.sh"
    "docs/MODEL_DOWNLOADS.md"
    "config/basalt/qwen4.json"
    "config/basalt/gemma4-26b.json"
    "profiles/qwen4-unbound-strata.profile"
    "templates/phase1/ssh/60-ai-server-hardening.conf"
    "templates/phase1/ufw/phase1-ufw-policy.txt"
    "templates/phase3/docker/daemon.json"
    "templates/phase6/backup-manifest.yaml"
    "templates/phase7/ufw-tailnet-policy.txt"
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

env_file="$(
    find "$root" -path "$root/.git" -prune -o \
        -name '.env*' ! -name '.env.example' -print -quit
)"
if [[ -n "$env_file" ]]; then
    printf 'ERROR: populated environment file found: %s\n' "$env_file" >&2
    failed=1
fi

if [[ "$failed" -ne 0 ]]; then
    exit 1
fi

printf 'Repository structure is valid.\n'
