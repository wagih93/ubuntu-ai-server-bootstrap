# Ubuntu Installation Checklist

## Before rebooting into the installer

- [ ] Windows boots twice with MSI disconnected.
- [ ] Windows `C:` is verified on Crucial.
- [ ] Crucial is disconnected or safely unavailable to the installer.
- [ ] Ubuntu USB is inserted and its UEFI entry is selected with `F8`.
- [ ] Ethernet is connected.
- [ ] Only MSI M450 appears as an internal install target.

## Partition layout

- [ ] `/boot/efi`: 1 GiB, FAT32, ESP.
- [ ] `/`: 120 GiB, ext4.
- [ ] `/srv`: remaining MSI space, ext4.
- [ ] GRUB target is MSI.
- [ ] No Crucial partition is selected.

## Installation options

- [ ] Normal administrator account created.
- [ ] Root login not enabled.
- [ ] OpenSSH Server enabled.
- [ ] Ubuntu Pro skipped unless intentionally required.
- [ ] Optional server snaps skipped.

## First boot

- [ ] USB removed after reboot instruction.
- [ ] Ubuntu boots with Crucial still disconnected.
- [ ] `lsblk` proves root/EFI/`/srv` are on MSI.
- [ ] `ssh` service is active.
- [ ] Network has an IPv4 address.
- [ ] Two clean reboots succeed.

## Reconnect Windows disk

- [ ] Ubuntu shut down cleanly.
- [ ] Crucial reconnected.
- [ ] ASUS F8 can select Windows and Ubuntu.
- [ ] Crucial volumes are inspected read-only in Linux first.
- [ ] No NTFS fstab entry is created from guessed UUIDs.

## Stop immediately when

- Crucial appears in the installer.
- Model, capacity, or partition identity is unexpected.
- Any formatter targets a Crucial partition.
- Ubuntu cannot boot with Crucial absent.
- Bootloader target is unclear.
