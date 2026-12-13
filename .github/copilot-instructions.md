# Copilot Instructions for the AI Server

You are implementing a safety-critical Ubuntu Server bootstrap repository. Preserve
Windows and all existing data.

## Absolute rules

- Never format, initialize, wipe, resize, repartition, clone, or modify an NVMe disk.
- Never install packages or change the host unless the current phase explicitly
  requires it and the user has approved the command.
- Never guess a disk, partition, UUID, serial, network interface, or mount point.
  Discover it with read-only commands and have the user confirm it.
- Never use `mkfs`, `wipefs`, `dd` to a block device, destructive `parted`,
  destructive `sgdisk`, `zpool`, or `mdadm` commands.
- Never edit GRUB, EFI, NVRAM, Secure Boot, firmware, or BCD.
- Never mount Windows/NTFS filesystems read-write. Default to read-only.
- Never expose SSH, Docker, databases, model APIs, or dashboards publicly.
- Never enable the Docker TCP socket.
- Never put passwords, SSH private keys, API tokens, Tailscale keys, BitLocker
  keys, or populated `.env` files into Git.
- Never commit model files, datasets, generated reports, logs, or backups.
- Never claim success until output and acceptance criteria are checked.

## Workflow

1. Read `README.md`, `docs/ARCHITECTURE.md`, and
   `docs/IMPLEMENTATION_PLAN.md`.
2. Implement only the requested phase.
3. State the files to be changed and the host commands that will run.
4. Prefer configuration generation and dry-run validation before host changes.
5. Keep each phase small and independently verifiable.
6. Add rollback instructions for every host-changing phase.
7. Do not silently suppress errors or turn failures into success.

## Shell requirements

- Bash scripts must use `set -Eeuo pipefail`.
- Quote variables.
- Validate required commands and paths.
- Use explicit errors.
- Separate read-only inventory scripts from host-changing scripts.
- Read-only scripts must not install packages, mount disks, edit files under
  `/etc`, change firewall rules, or restart services.

## Docker requirements

- Use Docker Engine and Compose v2.
- Pin tested image tags; do not use `latest`.
- Do not use privileged containers.
- Do not mount the Docker socket.
- Bind sensitive services to loopback or the trusted LAN by default.
- Add health checks, restart policies, explicit volumes, resource limits, and logs.
- Do not start containers automatically while reviewing a new phase.

## NVIDIA requirements

- Install only a driver supported by the installed Ubuntu LTS and RTX 5060 Ti.
- Keep Secure Boot enabled unless a separately reviewed recovery plan exists.
- If MOK enrollment is required, document the reboot/enrollment step.
- Verify `nvidia-smi` on the host before NVIDIA container tests.

## Acceptance behavior

Every phase must include:

- Prerequisites
- Exact acceptance checks
- Verification output
- Failure symptoms
- Rollback procedure
- A documented stop point
