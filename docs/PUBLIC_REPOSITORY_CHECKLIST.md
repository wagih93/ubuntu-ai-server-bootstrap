# Public Repository Checklist

Run this checklist before changing repository visibility:

```bash
git status --short
git ls-files -ci --exclude-standard
git grep -nEI \
  '(api[_-]?key|token|password|secret|tailscale.*key|private[_ -]?key)[[:space:]]*[:=][[:space:]]*[^$<{[:space:]]' \
  -- ':!docs/*.md' ':!*.example' || true
find . -path './.git' -prune -o -type f \
  \( -name '*.env' -o -name '*.pem' -o -name '*.key' -o -name '*.log' \
     -o -name '*.bak' \) -print
git --no-pager log --all --stat --oneline
```

Also verify:

- `.env`, keys, reports, logs, model payloads, backups, and local inventories are
  ignored and absent from tracked history.
- `.env.example` contains paths and placeholders, not credentials.
- No Tailscale auth key, API key, SSH private key, certificate, or BitLocker key
  exists in any branch/tag.
- GitHub repository, Actions, deployment, or environment secrets are reviewed
  separately; a source-tree scan cannot inspect them.
- The repository contains no private disk serial, UUID, personal address, account
  identifier, or operational log that should remain private.
- Documentation names third-party model/runtime licenses and does not bundle
  model weights.
- Public examples bind sensitive endpoints to loopback/private networks.
- A repository issue/contact path for security disclosure is available.

Only after the checklist passes:

```bash
gh repo edit --visibility public
```

If publication is later reverted, secret exposure cannot be undone merely by
making the repository private. Revoke affected credentials and rewrite the
repository history through a separately reviewed incident procedure.
