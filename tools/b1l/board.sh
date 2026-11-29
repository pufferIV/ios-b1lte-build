B2L_BOARD="${B2L_BOARD:-beyond2lte}"

case "$B2L_BOARD" in
beyond2lte)
  B2L_MODEL=SM-G975F
  B2L_BOOT_BLK=/dev/block/sda14
  B2L_BOOT_BYTES=57671680
  B2L_SYSTEM_BLK="${B2L_SYSTEM_BLK:-/dev/block/sda25}"
  B2L_SYSTEM_BYTES="${B2L_SYSTEM_BYTES:-5976883200}"
  B2L_USERDATA_BLK="${B2L_USERDATA_BLK:-/dev/block/sda31}"
  B2L_USERDATA_BYTES="${B2L_USERDATA_BYTES:-119126622208}"
  ;;
beyond1lte)
  B2L_MODEL=SM-G973F
  B2L_BOOT_BLK=/dev/block/sda14
  B2L_BOOT_BYTES=57671680
  B2L_SYSTEM_BLK=/dev/block/sda25
  B2L_SYSTEM_BYTES=7340032000
  B2L_USERDATA_BLK=/dev/block/sda34
  B2L_USERDATA_BYTES=499641200640
  ;;
*)
  echo "unknown B2L_BOARD '$B2L_BOARD' (beyond2lte or beyond1lte)" >&2
  return 1 2>/dev/null || exit 1
  ;;
esac

if [ -z "${ADB:-}" ]; then
  if command -v adb >/dev/null 2>&1; then
    ADB=adb
  elif command -v adb.exe >/dev/null 2>&1; then
    ADB=adb.exe
  else
    ADB="$HOME/Developer/android/platform-tools/adb"
  fi
fi

export B2L_BOARD B2L_MODEL B2L_BOOT_BLK B2L_BOOT_BYTES B2L_SYSTEM_BLK B2L_SYSTEM_BYTES B2L_USERDATA_BLK B2L_USERDATA_BYTES ADB

b2l_need() {
  local v
  for v in "$@"; do
    if [ -z "${!v:-}" ]; then
      echo "$v is not set for $B2L_BOARD: run tools/b1l/probe-device.sh with the phone in TWRP and export what it prints" >&2
      exit 1
    fi
  done
}

b2l_size() {
  stat -c %s "$1" 2>/dev/null || stat -f %z "$1"
}

b2l_sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | cut -c1-64
  else
    shasum -a 256 "$1" | cut -c1-64
  fi
}
