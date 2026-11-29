#!/bin/bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/../b1l/board.sh"
adb="$ADB${B2L_SERIAL:+ -s $B2L_SERIAL}"

echo "=== Device check for $B2L_BOARD ($B2L_MODEL) ==="

state=$($adb get-state 2>/dev/null </dev/null | tr -d '\r' || echo unknown)
echo "adb state: $state"
[ "$state" = recovery ] || { echo "ERROR: boot the phone into TWRP first" >&2; exit 1; }

root_uid=$($adb shell id -u </dev/null | tr -d '\r')
echo "uid: $root_uid"
[ "$root_uid" = 0 ] || { echo "ERROR: no root in recovery" >&2; exit 1; }

model=$($adb shell getprop ro.boot.em.model </dev/null | tr -d '\r')
echo "ro.boot.em.model: $model"
[ "$model" = "$B2L_MODEL" ] || { echo "ERROR: expected $B2L_MODEL" >&2; exit 1; }

b2l_need B2L_SYSTEM_BLK B2L_SYSTEM_BYTES B2L_USERDATA_BLK B2L_USERDATA_BYTES

check() {
  local name=$1 blk=$2 size=$3 dev actual mounted
  dev=$($adb shell readlink -f /dev/block/by-name/$name </dev/null | tr -d '\r')
  actual=$($adb shell blockdev --getsize64 "$dev" </dev/null | tr -d '\r')
  mounted=$($adb shell "grep -q '^$dev ' /proc/mounts && echo mounted || echo free" </dev/null | tr -d '\r')
  echo "$name -> $dev (expected $blk) size $actual (expected $size) $mounted"
  [ "$dev" = "$blk" ] || { echo "ERROR: $name points to $dev" >&2; exit 1; }
  [ "$actual" = "$size" ] || { echo "ERROR: $name has size $actual" >&2; exit 1; }
  [ "$mounted" = free ] || { echo "ERROR: $name is mounted" >&2; exit 1; }
}

check boot "$B2L_BOOT_BLK" "$B2L_BOOT_BYTES"
check system "$B2L_SYSTEM_BLK" "$B2L_SYSTEM_BYTES"
check userdata "$B2L_USERDATA_BLK" "$B2L_USERDATA_BYTES"

echo "ALL CHECKS PASSED"
