# Phase 6 Runbook — Monitoring, Backup, and Recovery

## Prerequisites

- Phase 5 acceptance checks have already passed.
- `templates/phase6/backup-manifest.yaml` has been reviewed and adapted.
- You reviewed:
  - `scripts/phase6-health-snapshot.sh`
  - `scripts/phase6-restore-test.sh`
- A backup archive exists for restore testing.

## Apply sequence

1. Capture host/container/GPU monitoring snapshot:

   ```bash
   ./scripts/phase6-health-snapshot.sh --output-dir ./reports
   ```

2. Execute isolated restore test:

   ```bash
   sudo ./scripts/phase6-restore-test.sh \
     --confirm I_UNDERSTAND_PHASE6_HOST_CHANGES \
     --backup-archive /srv/backups/<backup-file>.tar.zst \
     --expected-path "<expected-restored-path>"
   ```

3. Review restore output in `/srv/backups/restore-test-*`.

## Exact acceptance checks

```bash
./scripts/phase6-health-snapshot.sh --output-dir ./reports
sudo ./scripts/phase6-restore-test.sh \
  --confirm I_UNDERSTAND_PHASE6_HOST_CHANGES \
  --backup-archive /srv/backups/<backup-file>.tar.zst
```

## Verification output

- Monitoring report exists at `./reports/phase6-health-snapshot-*.txt`.
- Restore test log exists at
  `/srv/backups/restore-test-*/phase6-restore-test.log`.
- One backup is restored into an isolated location.
- Alert thresholds and log-retention limits are defined in
  `templates/phase6/backup-manifest.yaml`.

## Failure symptoms

- Health snapshot exits non-zero with `FAIL:`.
- Restore test exits non-zero with `ERROR:` or `FAIL:`.
- Restore target is outside `/srv/backups`.
- Expected restored files are missing.

## UPS shutdown procedure (documented baseline)

1. Ensure UPS agent service status is known (`systemctl status` for the chosen UPS service).
2. Verify shutdown thresholds are documented and reviewed.
3. Confirm clean service-stop order:
   - Inference services
   - Docker containers
   - Host shutdown
4. Perform one controlled simulation in a maintenance window.
5. Record observed timings and recovery behavior in local operations notes.

## Rollback procedure

- Keep current SSH session open while reverting.
- Remove restore-test directory if cleanup is required:

  ```bash
  sudo rm -rf /srv/backups/restore-test-<timestamp>
  ```

- Re-run `./scripts/phase6-health-snapshot.sh --output-dir ./reports`.

## Documented stop point

Stop Phase 6 immediately if:

- Restore test cannot stay isolated under `/srv/backups`.
- Backup archive integrity is uncertain.
- Monitoring output shows unresolved SSH/Docker/GPU failures.
