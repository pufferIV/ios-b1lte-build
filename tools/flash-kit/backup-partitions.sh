#!/bin/bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../b1l/board.sh"
adb="$ADB${B2L_SERIAL:+ -s $B2L_SERIAL}"

dest_root="${B2L_BACKUP_DIR:-$HOME/b2l-backups}"
dest="$dest_root/$B2L_BOARD-$(date +%Y%m%d_%H%M%S)"
mkdir -p "$dest"

[ "$($adb get-state </dev/null | tr -d '\r')" = recovery ] || { echo "ERROR: phone is not in TWRP" >&2; exit 1; }
[ "$($adb shell id -u </dev/null | tr -d '\r')" = 0 ] || { echo "ERROR: no root" >&2; exit 1; }
model=$($adb shell getprop ro.boot.em.model </dev/null | tr -d '\r')
[ "$model" = "$B2L_MODEL" ] || { echo "ERROR: model is $model, expected $B2L_MODEL" >&2; exit 1; }

names="boot recovery dtb dtbo vbmeta efs sec_efs cpefs system keystorage param up_param persistent steady misc uh uhcfg"
if [ "${B2L_BACKUP_USERDATA:-0}" = 1 ]; then names="$names userdata"; fi

echo "Backup destination: $dest"
for name in $names; do
  dev=$($adb shell readlink -f /dev/block/by-name/$name </dev/null | tr -d '\r')
  if [ -z "$dev" ] || [ "$dev" = "/dev/block/by-name/$name" ]; then
    echo "skip $name: no such by-name entry"
    continue
  fi
  if [ "$($adb shell "grep -q '^$dev ' /proc/mounts && echo m || echo f" </dev/null | tr -d '\r')" = m ]; then
    echo "skip $name: $dev is mounted"
    continue
  fi
  size=$($adb shell blockdev --getsize64 "$dev" </dev/null | tr -d '\r')
  echo "--- $name ($dev, $size bytes)"
  phone_hash=$($adb shell "dd if=$dev bs=4194304 2>/dev/null | sha256sum" </dev/null | tr -d '\r' | cut -c1-64)
  $adb pull "$dev" "$dest/$name.img" >/dev/null
  host_hash=$(b2l_sha256 "$dest/$name.img")
  echo "$host_hash  $name.img" >> "$dest/SHA256SUMS.txt"
  if [ "$host_hash" = "$phone_hash" ] && [ "$(b2l_size "$dest/$name.img")" = "$size" ]; then
    echo "ok"
  else
    echo "ERROR: $name backup does not match the phone (phone $phone_hash, host $host_hash)" >&2
    exit 1
  fi
done

echo "Backup complete in $dest"
echo "These images contain the IMEI and other identifiers: never commit or share them."
