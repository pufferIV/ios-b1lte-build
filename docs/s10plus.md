# Galaxy S10+ (SM-G975F, beyond2lte)

This repository was written for the Galaxy S10 (SM-G973F). The XNU kernel and the EFI loader already target the `beyond2lte` board (see `scripts/b2l_board.py`), so the S10+ port is mostly the flashing tools and a few device constants. It has not been run on a real S10+: everything below marked unverified needs a check on the phone.

## What changed

| Area | S10 value | S10+ handling |
| --- | --- | --- |
| Board selection | `beyond1lte` | `B2L_BOARD` now defaults to `beyond2lte` in `tools/b1l/board.sh` (the Python scripts already did) |
| Model guard | `SM-G973F` | `SM-G975F` from `board.sh`, checked on `ro.boot.em.model` before every write |
| BOOT | `sda14`, 57 671 680 bytes | same, as documented for the S10+ by `orhunnx/beyond2lte-ios` |
| USERDATA | `sda34` | `sda31` (from `scripts/pull-b2l-unified-logs.py` of the S10+ port); size read from the phone |
| SYSTEM | `sda25`, 7 340 032 000 bytes | not known for the S10+: read from the phone with `tools/b1l/probe-device.sh` |
| Battery design capacity | 3400 mAh | 4100 mAh (`B2L_DESIGN_CAPACITY_MAH`, set `-DB2L_DESIGN_CAPACITY_MAH=3400` to build for the S10) |
| UEFI platform | `beyond1ltePkg` derived by `make-board-platform.py` | not needed: use the `beyond2lte-uefi` overlay as is |

The flash tools also had bugs that would have stopped them on any phone: `UID` is a read-only variable in bash, `flash-images.sh` wrote to a file named `sda14` instead of `/dev/block/sda14`, compared the readback of the whole partition with the hash of a smaller image, and pushed multi-GB images into recovery's RAM. `flash-images.sh` now delegates to `flash-boot.sh` and `flash-chunked.sh`, and writes BOOT last so an interrupted flash still leaves a phone that boots recovery.

## Procedure

1. Build host: a Mac with Xcode and the iOS 26.5 KDK is still required for the kernel, the root image and the SYSTEM image (see `docs/build.md`). Flashing itself can run from WSL.
2. Phone in TWRP with root ADB. In WSL, `board.sh` uses `adb` if it is installed there, otherwise `adb.exe` from Windows. Set `B2L_SERIAL` if several devices are attached.
3. `bash tools/b1l/probe-device.sh` prints the real `by-name` block, size and mount state of boot, system, super and userdata, then three `export` lines. Run them in your shell. If `system` and `super` are different partitions the script warns: stop and find out which one holds the Android container before going on.
4. `bash tools/flash-kit/check-device.sh` must end with `ALL CHECKS PASSED`.
5. `bash tools/flash-kit/backup-partitions.sh` saves boot, recovery, dtb, dtbo, vbmeta, efs, sec_efs, cpefs, system, keystorage, param, up_param, persistent, steady, misc, uh and uhcfg into `~/b2l-backups` (set `B2L_BACKUP_USERDATA=1` to add userdata). These contain the IMEI.
6. Build `boot.img`, `system.img` and `userdata.img`, put them in `tools/flash-kit/images/` (or set `B2L_IMAGES_DIR`), then `bash tools/flash-kit/flash-images.sh`. It asks you to type the model before writing.

Going back to Android requires Odin with the stock SM-G975F firmware.

## Unverified on a real S10+

- The SYSTEM/super block and size, and that `userdata` is really `sda31` on your unit.
- The Wi-Fi pin graph (`gpg0-5` for WL_EN, `gpa0-7` for host wake, PCIe0 at `0x13ED0000`) was measured on the S10. The loader builds its own device tree, so the phandle values are internal, but the pins and addresses must match the S10+ DTB.
- Battery: the fuel gauge access is the same code as on the S10; 4100 mAh is the S10+ rated typical capacity, not read from your phone's DTB.
- Panel: the S10 DDI id is `0x37 0x4d` and the S10+ reference is `0x38 0x4e`. The framebuffer comes from the UEFI GOP, so the kernel should not care.
- Audio: the speaker path in `B2LAudio.h` was measured on the S10 and audio is parked anyway.
- RAM: `common/memory/b2l_ram_ranges.h` is for the 8 GB S10+. The 12 GB model (1 TB) has different banks and is not covered.
- Boot menu keys and the `sec_ts` touch panel are expected to match, since the S10 measurements matched the S10+ reference, but nothing has run here.
