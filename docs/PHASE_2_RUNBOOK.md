# Phase 2 Runbook — NVIDIA Driver and GPU Validation

## Prerequisites

- Phase 1 acceptance checks have already passed.
- `scripts/phase2-gpu-probe.sh` has been reviewed.
- Current SSH session is active and a second session/device is available.
- You are prepared to reboot if MOK enrollment is required.

## Apply sequence

1. Run the read-only Phase 2 probe:

   ```bash
   ./scripts/phase2-gpu-probe.sh --output-dir ./reports
   ```

2. Select the driver package from probe output:
   - Use the `Recommended package:` line from `ubuntu-drivers devices`.
   - Stop if no recommended driver is reported.

3. Perform manual reviewed installation (no unattended automation):

   ```bash
   sudo apt-get update
   sudo apt-get install "<recommended-driver-package>"
   sudo reboot
   ```

4. If Secure Boot is enabled and installer prompts for MOK setup, complete the
   MOK enrollment checklist below during reboot.

5. After reboot, rerun:

   ```bash
   ./scripts/phase2-gpu-probe.sh --output-dir ./reports
   ```

## MOK enrollment checklist (if required)

1. During package install, set and record the temporary MOK password.
2. Reboot when prompted.
3. In the blue MOK manager screen:
   - Select `Enroll MOK`.
   - Select `Continue`.
   - Select `Yes`.
   - Enter the temporary MOK password.
4. Complete reboot back into Ubuntu.
5. Verify the signed module with `modinfo -F signer nvidia`.

## Exact acceptance checks

```bash
ubuntu-drivers devices
nvidia-smi
dkms status
```

## Verification output

- Probe report exists at `./reports/phase2-gpu-probe-*.txt`.
- `ubuntu-drivers devices` reports a recommended package.
- `nvidia-smi` succeeds.
- `dkms status` succeeds and lists NVIDIA module entries when installed.
- If Secure Boot is enabled, `modinfo -F signer nvidia` is non-empty.

## Failure symptoms

- Probe script exits non-zero with `FAIL:`.
- `ubuntu-drivers devices` has no recommended driver line.
- `nvidia-smi` fails or command is missing.
- `dkms status` fails.
- Secure Boot is enabled and NVIDIA module signer is empty.

## Rollback procedure

- Keep the active SSH session open while reverting.
- Remove the installed NVIDIA driver package manually:

  ```bash
  sudo apt-get remove --purge "<installed-driver-package>"
  sudo apt-get autoremove --purge
  sudo reboot
  ```

- Rerun `./scripts/phase2-gpu-probe.sh --output-dir ./reports` to confirm
  rollback state.

## Documented stop point

Stop Phase 2 immediately if:

- The selected driver is not marked `recommended`.
- `nvidia-smi` fails after reboot.
- Secure Boot implications are unclear or MOK enrollment is incomplete.
- Any probe step indicates unsigned/unsupported NVIDIA module behavior.
