# Host Naming and Layout

## Suggested values

- Hostname: `ai-server`
- Trusted LAN description: document after first boot
- Tailnet hostname: document after Tailscale enrollment
- Projects: `/srv/projects`
- Models: `/srv/ai/models`
- Container data: `/srv/containers`
- Reports: repository-local `reports/`, excluded from Git

## Identity discovery

Never infer a disk identity from a Linux device name such as `/dev/nvme0n1`.
Device names can change. Confirm:

```bash
lsblk -o NAME,MODEL,SERIAL,SIZE,FSTYPE,UUID,LABEL,MOUNTPOINTS
sudo blkid
findmnt --verify
```

Record the exact output in a local report before any mount or fstab configuration.
