# Phase Prompts for Copilot

Run these prompts in repository order.

## Phase 0

```text
Inspect this repository and the current Ubuntu host. Implement only read-only
verification for the independent-boot and storage gate. Do not mount disks, install
packages, edit /etc, change firewall rules, or modify boot files. Use
./scripts/verify-phase0-install.sh with explicitly confirmed disk model substrings,
generate reports under ./reports, and stop if any required Ubuntu mount resolves to
the Crucial disk.
```

## Phase 1

```text
Implement Phase 1 from docs/IMPLEMENTATION_PLAN.md. Generate reviewed base-OS,
SSH, and firewall configuration artifacts plus explicit apply/rollback steps.
Use scripts/phase1-package-update.sh, scripts/phase1-apply-ssh-template.sh,
templates/phase1/ufw/phase1-ufw-policy.txt, and scripts/phase1-health-check.sh
as the reviewed Phase 1 workflow. Do not execute package installation or
host-changing commands automatically.
```

## Phase 2

```text
Implement the Phase 2 NVIDIA probe and supported-driver selection workflow.
Preserve Secure Boot, document MOK handling, and do not install a driver until
the exact Ubuntu release and recommended package are reported. Use
scripts/phase2-gpu-probe.sh and docs/PHASE_2_RUNBOOK.md for the reviewed workflow.
```

## Phase 3

```text
Implement Phase 3 Docker Engine, Compose v2, and NVIDIA Container Toolkit
configuration. Keep Docker TCP disabled, use no privileged containers, pin all
images, and include a GPU test plus rollback. Use scripts/phase3-docker-probe.sh,
docs/PHASE_3_RUNBOOK.md, and templates/phase3/docker/daemon.json as the reviewed
Phase 3 artifacts.
```

## Phase 4

```text
Implement the /srv directory and least-privilege storage plan. Generate commands
and permissions documentation using scripts/phase4-apply-srv-layout.sh,
scripts/phase4-storage-audit.sh, and docs/PHASE_4_RUNBOOK.md. Do not mount
Windows partitions and do not modify disks.
```

## Phase 5

```text
Implement the selected inference profile without starting it automatically.
Keep the Strata Qwen4 Compact and llama.cpp GGUF workflows mutually exclusive,
require a private bind and API key, pin every container image, and preserve
model state under /srv. Use docs/QWEN4_SETUP.md,
compose/llamacpp.compose.yml, scripts/inference-health-check.sh, and
docs/PHASE_5_RUNBOOK.md. Stop on public exposure or concurrent resident backends.
```

## Phase 6

```text
Implement model-aware monitoring, backup manifests, and a restore test for
Phase 6. Use Strata/llama.cpp metrics for queue, latency, context, and TPS; use
Netdata/nvtop for host and GPU telemetry. Do not include model payloads or
secrets. Make destructive restore behavior require an explicitly reviewed
target. Use docs/MONITORING.md, scripts/phase6-health-snapshot.sh,
scripts/phase6-restore-test.sh, templates/phase6/backup-manifest.yaml, and
docs/PHASE_6_RUNBOOK.md as the reviewed Phase 6 artifacts.
```

## Phase 7

```text
Implement Tailscale and UFW hardening for Phase 7. Expose no public ports.
Require an existing SSH session, test a second connection, and include rollback
commands before closing the session. Use templates/phase7/ufw-tailnet-policy.txt,
scripts/phase7-apply-ufw-tailnet.sh, scripts/phase7-tailnet-audit.sh, and
docs/PHASE_7_RUNBOOK.md as the reviewed Phase 7 artifacts.
```
