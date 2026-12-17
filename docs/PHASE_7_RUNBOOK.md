# Phase 7 Runbook — Tailscale and Remote-Access Hardening

## Prerequisites

- Phase 6 acceptance checks have already passed.
- `tailscaled` service is installed and authenticated.
- You reviewed:
  - `templates/phase7/ufw-tailnet-policy.txt`
  - `scripts/phase7-apply-ufw-tailnet.sh`
  - `scripts/phase7-tailnet-audit.sh`
- One active SSH session is open and a second session/device is ready.

## Apply sequence

1. Apply reviewed UFW policy with Tailscale-first SSH access:

   ```bash
   sudo ./scripts/phase7-apply-ufw-tailnet.sh \
     --confirm I_UNDERSTAND_PHASE7_HOST_CHANGES \
     --tailscale-interface tailscale0 \
     --ssh-port 22 \
     --inference-port 8080
   ```

2. After second-session verification, enable UFW:

   ```bash
   sudo ./scripts/phase7-apply-ufw-tailnet.sh \
     --confirm I_UNDERSTAND_PHASE7_HOST_CHANGES \
     --tailscale-interface tailscale0 \
     --ssh-port 22 \
     --inference-port 8080 \
     --enable-ufw
   ```

3. Run read-only hardening audit:

   ```bash
   ./scripts/phase7-tailnet-audit.sh --output-dir ./reports
   ```

4. Perform manual router validation:
   - Confirm no forwarded SSH, Docker, database, or inference ports.

## Exact acceptance checks

```bash
tailscale status
systemctl is-active tailscaled
ufw status verbose
./scripts/phase7-tailnet-audit.sh --output-dir ./reports
```

## Verification output

- UFW apply log exists under
  `/var/backups/ubuntu-ai-server-bootstrap/phase7-ufw-*/phase7-ufw-apply.log`.
- Tailnet audit report exists at `./reports/phase7-tailnet-audit-*.txt`.
- SSH is reachable from authorized tailnet device.
- UFW rules reference `tailscale0` for SSH.
- Port 8080 is allowed only on `tailscale0` (or one explicitly reviewed CIDR)
  and denied elsewhere.
- Sensitive files are absent from tracked Git files.

## Failure symptoms

- UFW apply/audit exits non-zero with `ERROR:` or `FAIL:`.
- `tailscaled` is not active.
- Inference port is publicly exposed.
- No tailnet SSH rule appears in UFW status.
- Sensitive files appear in Git tracking.

## Rollback procedure

- Keep current SSH session open while reverting.
- Restore `/etc/ufw/user.rules` and `/etc/ufw/user6.rules` from the backup path
  printed by `scripts/phase7-apply-ufw-tailnet.sh`.
- Reload UFW and rerun `./scripts/phase7-tailnet-audit.sh --output-dir ./reports`.

## Documented stop point

Stop Phase 7 immediately if:

- SSH cannot be verified from an authorized tailnet device.
- UFW rules block both active sessions.
- Any sensitive service port appears publicly reachable.
- Router forwarding state cannot be confirmed.
