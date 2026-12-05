#!/bin/sh
set -u
ADB=${ADB:-adb}
OUT=${1:-wifi-fw}
mkdir -p "$OUT"
$ADB shell 'mount /vendor 2>/dev/null; mount -o ro /dev/block/mapper/vendor /vendor 2>/dev/null; mount -o ro /dev/block/mapper/vendor_a /vendor 2>/dev/null; mount /system_root 2>/dev/null; mount /efs 2>/dev/null; true' >/dev/null 2>&1
$ADB shell 'find /vendor /system /system_root/vendor /efs /data/vendor -type f \( -iname "*bcmdhd*" -o -iname "*nvram*" -o -iname "*.clm_blob" -o -iname "*clm*blob*" -o -iname "*.hcd" -o -iname "*4375*" -o -iname "*wifi*.conf" -o -iname "*.cal" -o -iname "*.cfg" \) 2>/dev/null | grep -iE "wifi|wlan|bcm|bt|firmware|nvram|clm|etc/wifi" ' > "$OUT/candidates.txt"
cat "$OUT/candidates.txt"
while IFS= read -r f; do
	f=$(printf '%s' "$f" | tr -d '\r')
	[ -n "$f" ] || continue
	d="$OUT/files$(dirname "$f")"
	mkdir -p "$d"
	$ADB pull "$f" "$d/" >/dev/null 2>&1 </dev/null
done < "$OUT/candidates.txt"
(cd "$OUT" && find files -type f -exec ls -l {} \; | awk '{print $5, $NF}')
