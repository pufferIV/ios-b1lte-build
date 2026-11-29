#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/../b1l/board.sh"
adb="$ADB${B2L_SERIAL:+ -s $B2L_SERIAL}"
images="${B2L_IMAGES_DIR:-$here/images}"

b2l_need B2L_SYSTEM_BLK B2L_SYSTEM_BYTES B2L_USERDATA_BLK B2L_USERDATA_BYTES

[ "$($adb get-state </dev/null | tr -d '\r')" = recovery ] || { echo "ERROR: phone is not in TWRP" >&2; exit 1; }
[ "$($adb shell id -u </dev/null | tr -d '\r')" = 0 ] || { echo "ERROR: no root" >&2; exit 1; }
model=$($adb shell getprop ro.boot.em.model </dev/null | tr -d '\r')
[ "$model" = "$B2L_MODEL" ] || { echo "ERROR: model is $model, expected $B2L_MODEL" >&2; exit 1; }

for img in boot.img system.img userdata.img; do
  [ -f "$images/$img" ] || { echo "ERROR: $images/$img not found" >&2; exit 1; }
  echo "found $img ($(b2l_size "$images/$img") bytes)"
done

[ "$(b2l_size "$images/boot.img")" -le "$B2L_BOOT_BYTES" ] || { echo "ERROR: boot.img is larger than BOOT" >&2; exit 1; }
[ "$(b2l_size "$images/system.img")" -le "$B2L_SYSTEM_BYTES" ] || { echo "ERROR: system.img is larger than SYSTEM" >&2; exit 1; }
[ "$(b2l_size "$images/userdata.img")" -le "$B2L_USERDATA_BYTES" ] || { echo "ERROR: userdata.img is larger than USERDATA" >&2; exit 1; }

echo "This erases Android userdata and replaces SYSTEM and BOOT on $B2L_MODEL."
if [ "${B2L_ASSUME_YES:-0}" != 1 ]; then
  read -r -p "Type the model ($B2L_MODEL) to continue: " answer
  [ "$answer" = "$B2L_MODEL" ] || { echo "aborted" >&2; exit 1; }
fi

echo "=== system ($B2L_SYSTEM_BLK) ==="
bash "$here/../b1l/flash-chunked.sh" "$images/system.img" system "$B2L_SYSTEM_BLK" "$B2L_SYSTEM_BYTES"

echo "=== userdata ($B2L_USERDATA_BLK) ==="
bash "$here/../b1l/flash-chunked.sh" "$images/userdata.img" userdata "$B2L_USERDATA_BLK" "$B2L_USERDATA_BYTES"

echo "=== boot ($B2L_BOOT_BLK) ==="
bash "$here/../b1l/flash-boot.sh" "$images/boot.img" "$(b2l_sha256 "$images/boot.img")"

echo "Done. Reboot with: $adb reboot"
