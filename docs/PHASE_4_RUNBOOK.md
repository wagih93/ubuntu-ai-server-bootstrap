# Phase 4 Runbook — `/srv` Storage Layout and Permissions

## Prerequisites

- Phase 3 acceptance checks have already passed.
- `findmnt /srv` confirms the expected Linux filesystem (not Windows NTFS).
- You reviewed:
  - `scripts/phase4-apply-srv-layout.sh`
  - `scripts/phase4-storage-audit.sh`
- Service user/group values are confirmed.

## Apply sequence

1. Apply the `/srv` layout:

   ```bash
   sudo ./scripts/phase4-apply-srv-layout.sh \
     --confirm I_UNDERSTAND_PHASE4_HOST_CHANGES \
     --service-user "<service-user>" \
     --service-group "<service-group>"
   ```

2. Run read-only acceptance audit:

   ```bash
   ./scripts/phase4-storage-audit.sh \
     --service-user "<service-user>" \
     --service-group "<service-group>" \
     --output-dir ./reports
   ```

## Exact acceptance checks

```bash
findmnt /srv
./scripts/phase4-storage-audit.sh \
  --service-user "<service-user>" \
  --service-group "<service-group>" \
  --output-dir ./reports
```

## Verification output

- Apply log exists under
  `/var/backups/ubuntu-ai-server-bootstrap/phase4-srv-*/phase4-apply.log`.
- Rollback helper script exists under
  `/var/backups/ubuntu-ai-server-bootstrap/phase4-srv-*/rollback-phase4-srv-layout.sh`.
- Audit report exists at `./reports/phase4-storage-audit-*.txt`.
- Audit prints `PASS: Phase 4 storage audit passed.`
- Runtime/model/secret/metrics directories exist under `/srv/ai`.
- `/srv/ai/secrets` has mode `0700`.
- Strata and llama.cpp state directories are separate.
- Model, state, project, container, and backup paths do not overlap.

## Failure symptoms

- Apply or audit script exits non-zero with `ERROR:` or `FAIL:`.
- Any directory has unexpected owner/group/mode.
- Any world-writable directory exists under `/srv`.
- Backup path overlaps container data path.
- `/srv` resolves to NTFS/Windows filesystem.

## Rollback procedure

- Keep current SSH session open while reverting.
- Run the rollback script printed by
  `scripts/phase4-apply-srv-layout.sh` from the generated backup directory.
- Rerun the storage audit after rollback.

## Documented stop point

Stop Phase 4 immediately if:

- `/srv` is mounted from Windows/NTFS media.
- Service user/group identity is uncertain.
- Any permission correction would affect unexpected paths.
