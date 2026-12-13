# Target Architecture

## Hardware

- ASUS PRIME B840M-A WIFI
- AMD Ryzen 5 7500F
- NVIDIA GeForce RTX 5060 Ti 16GB
- 32 GB DDR5
- MSI M450 1 TB: Ubuntu Server
- Crucial P3 4 TB: Windows 11 and Windows data

## Storage design

### MSI M450

| Mount point | Filesystem | Purpose |
|---|---|---|
| `/boot/efi` | FAT32 | Ubuntu EFI/GRUB on MSI only |
| `/` | ext4 | Ubuntu OS and runtime |
| `/srv` | ext4 | Projects, models, containers, backups, shared data |

Required `/srv` layout:

```text
/srv/
  ai/
    models/
    inference/
  projects/
  containers/
  backups/
  shared/
```

### Crucial P3

Owned by Windows. Linux access, if later enabled, must:

- Identify volumes by model, serial, UUID, and filesystem label.
- Prefer read-only mounts.
- Never mount hibernated NTFS filesystems read-write.
- Treat Windows Fast Startup as a mount hazard.
- Never add a mount to `/etc/fstab` from assumptions.

## Service layers

1. Ubuntu Server base and OpenSSH.
2. NVIDIA proprietary driver with `nvidia-smi`.
3. Docker Engine and Compose v2.
4. NVIDIA Container Toolkit.
5. One approved inference engine.
6. Optional PostgreSQL, Redis, and monitoring.
7. Tailscale for private remote access.

## Network model

- SSH, Docker applications, and model APIs are not public.
- UFW remains enabled.
- Tailscale is the preferred remote-access path.
- LAN access is allowed only for explicitly needed services.
- Sensitive ports bind to loopback or trusted networks by default.

## Startup dependencies

- Windows must boot with MSI absent.
- Ubuntu must boot with Crucial absent.
- Each SSD must own its own EFI bootloader.
- GRUB must not be installed to the Crucial EFI partition.
- ASUS F8 is the normal OS selection mechanism.
