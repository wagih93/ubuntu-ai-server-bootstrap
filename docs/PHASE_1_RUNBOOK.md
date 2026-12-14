# Phase 1 Runbook — Base OS, SSH, Updates, and Time Sync

## Prerequisites

- Phase 0 acceptance checks have already passed.
- Active SSH session is open and a second terminal/device is available.
- You reviewed:
  - `scripts/phase1-package-update.sh`
  - `scripts/phase1-apply-ssh-template.sh`
  - `templates/phase1/ufw/phase1-ufw-policy.txt`
- You are prepared to run host-changing commands as `root`/`sudo`.

## Apply sequence

1. Apply package updates and NTP settings:

   ```bash
   sudo ./scripts/phase1-package-update.sh \
     --confirm I_UNDERSTAND_PHASE1_HOST_CHANGES \
     --timezone "<Area/City>"
   ```

2. Apply SSH hardening drop-in:

   ```bash
   sudo ./scripts/phase1-apply-ssh-template.sh \
     --confirm I_UNDERSTAND_PHASE1_HOST_CHANGES
   ```

3. Review and apply UFW policy commands manually:

   ```bash
   sudo ufw status numbered > ./reports/ufw-before-phase1.txt
   cat templates/phase1/ufw/phase1-ufw-policy.txt
   ```

4. Run read-only acceptance checks:

   ```bash
   ./scripts/phase1-health-check.sh --output-dir ./reports
   ```

## Exact acceptance checks

```bash
systemctl is-active ssh
timedatectl show --property=Timezone --property=NTPSynchronized
dpkg --audit
apt-mark showhold
ufw status verbose
```

## Verification output

- `scripts/phase1-package-update.sh` writes:
  - `/var/backups/ubuntu-ai-server-bootstrap/phase1-base-*/phase1-package-update.log`
- `scripts/phase1-apply-ssh-template.sh` writes:
  - `/var/backups/ubuntu-ai-server-bootstrap/phase1-ssh-*/phase1-ssh-apply.log`
- `scripts/phase1-health-check.sh` writes:
  - `./reports/phase1-health-check-*.txt`
- Health check prints `PASS: Phase 1 health checks passed.`

## Failure symptoms

- Any script exits non-zero with `ERROR:` or `FAIL:`.
- `systemctl is-active ssh` is not `active`.
- `NTPSynchronized` is not `yes`.
- `dpkg --audit` reports package issues.
- UFW rules do not match the reviewed policy.

## Rollback procedure

- **Packages:** package upgrades are not directly reversible. Restore from host
  snapshot/image backup if a full rollback is required.
- **SSH template rollback:** run the rollback commands printed by
  `scripts/phase1-apply-ssh-template.sh`.
- **UFW rollback:** restore to the previously reviewed rule set from backup
  before enabling public-facing access, using `./reports/ufw-before-phase1.txt`
  as the baseline.

## Documented stop point

Stop Phase 1 immediately if:

- SSH status is not `active`.
- The second SSH session cannot connect after SSH/UFW changes.
- `dpkg --audit` reports unresolved package issues.
- Time synchronization cannot reach `NTPSynchronized=yes`.
