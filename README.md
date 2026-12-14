# Ubuntu AI Server Bootstrap

A Copilot-ready, staged repository for converting the MSI M450 installation into a
stable Ubuntu Server AI host after the Windows migration to the Crucial P3 has been
verified independently.

## Hardware target

| Component | Target |
|---|---|
| CPU | AMD Ryzen 5 7500F |
| GPU | NVIDIA GeForce RTX 5060 Ti 16GB |
| RAM | 32 GB DDR5 |
| Windows disk | Crucial P3 4 TB |
| Ubuntu disk | MSI M450 1 TB |
| Server OS | Ubuntu Server 26.04 LTS, amd64 |

## Safety gate

Do not implement this repository on Ubuntu until:

1. Windows boots twice with the MSI physically absent.
2. Ubuntu is installed on the MSI with the Crucial physically absent or definitively
   unavailable to the installer.
3. `lsblk`, `findmnt /`, `findmnt /boot/efi`, and `efibootmgr -v` prove that all
   Ubuntu boot and system partitions are on the MSI.
4. SSH access works and a second terminal/device is available for recovery.

## Repository workflow

1. Clone the repository on Ubuntu.
2. Copy `.env.example` to `.env` and keep `.env` uncommitted.
3. Run the read-only host inventory:

```bash
./scripts/collect-host-inventory.sh ./reports
```

4. Run the Phase 0 storage/boot gate:

```bash
./scripts/verify-phase0-install.sh \
  --ubuntu-disk-model "<confirmed-ubuntu-model-substring>" \
  --windows-disk-model "<confirmed-windows-model-substring>" \
  --output-dir ./reports
```

5. Review `docs/IMPLEMENTATION_PLAN.md`.
6. Ask Copilot to implement one phase at a time.
7. Review every generated command and diff before execution.
8. Run phase acceptance checks before continuing.

## Planned phases

- Phase 0: Installation and storage verification
- Phase 1: Base OS, SSH, updates, and time synchronization
- Phase 2: NVIDIA driver and GPU validation
- Phase 3: Docker Engine and NVIDIA Container Toolkit
- Phase 4: Secure storage and directory layout
- Phase 5: First local inference service
- Phase 6: Monitoring, backup, and restore tests
- Phase 7: Tailscale and hardened remote access

See `docs/IMPLEMENTATION_PLAN.md` for exact deliverables and stop conditions.

## Current implementation policy

This repository contains planning, Phase 0 read-only verification helpers,
reviewed Phase 1 scripts/templates, a Phase 2 read-only GPU/driver probe, and
Phase 3 Docker/NVIDIA Toolkit review artifacts, plus Phase 4 storage layout
apply/audit scripts. Phase 5 includes a pinned Ollama compose stack and health
checks. Phase 6 includes monitoring snapshots, backup manifest templates, and
isolated restore-test tooling. Phase 7 adds Tailscale/UFW hardening artifacts.
Host-changing scripts are provided for manual, explicit execution only and are
never run automatically.

Disk formatting/partitioning, bootloader changes, and service deployment beyond
the current implemented phase remain intentionally deferred.

## Quick checks

```bash
git status --short
./scripts/validate-structure.sh
./scripts/collect-host-inventory.sh ./reports
```
