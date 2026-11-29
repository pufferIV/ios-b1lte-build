#!/bin/bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/board.sh"
adb="$ADB${B2L_SERIAL:+ -s $B2L_SERIAL}"

[ "$($adb get-state </dev/null | tr -d '\r')" = recovery ] || { echo "phone is not in TWRP" >&2; exit 1; }
[ "$($adb shell id -u </dev/null | tr -d '\r')" = 0 ] || { echo "no root in recovery" >&2; exit 1; }
model=$($adb shell getprop ro.boot.em.model </dev/null | tr -d '\r')
[ "$model" = "$B2L_MODEL" ] || { echo "model is '$model', expected $B2L_MODEL" >&2; exit 1; }

probe() {
  local name=$1 dev size mounted
  dev=$($adb shell readlink -f /dev/block/by-name/$name </dev/null | tr -d '\r')
  [ -n "$dev" ] && [ "$dev" != "/dev/block/by-name/$name" ] || return 1
  size=$($adb shell blockdev --getsize64 $dev </dev/null | tr -d '\r')
  mounted=$($adb shell "grep -q '^$dev ' /proc/mounts && echo mounted || echo free" </dev/null | tr -d '\r')
  echo "$name $dev $size $mounted"
}

for name in boot system super userdata; do
  if line=$(probe $name); then
    echo "by-name/$name: $line" >&2
  else
    echo "by-name/$name: not found" >&2
  fi
done

read -r _ sys_dev sys_size _ <<<"$(probe system || probe super || echo '- - - -')"
read -r _ boot_dev boot_size _ <<<"$(probe boot || echo '- - - -')"
read -r _ data_dev data_size _ <<<"$(probe userdata || echo '- - - -')"

if [ "$sys_dev" != "-" ] && [ "$(probe super | cut -d' ' -f2)" != "$sys_dev" ]; then
  echo "WARNING: by-name system and super are different partitions, do not continue until you know which one holds the Android container" >&2
fi

echo "export B2L_BOARD=$B2L_BOARD"
echo "export B2L_SYSTEM_BLK=$sys_dev B2L_SYSTEM_BYTES=$sys_size"
echo "export B2L_USERDATA_BLK=$data_dev B2L_USERDATA_BYTES=$data_size"
echo "boot: $boot_dev $boot_size (expected $B2L_BOOT_BLK $B2L_BOOT_BYTES)" >&2
