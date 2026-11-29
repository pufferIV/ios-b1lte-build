#!/bin/bash
set -euo pipefail
tag=${1:?release tag holding extras.tar}
root="${B2L_ROOT:?B2L_ROOT is not set}"
image="$root/out/system/b1l-system.img"
[[ -f "$image" ]] || { echo "missing $image" >&2; exit 1; }

work="$(mktemp -d)"
gh release download "$tag" --repo "${GITHUB_REPOSITORY:?}" --pattern extras.tar --dir "$work"
tar -xf "$work/extras.tar" -C "$work"
[[ -d "$work/extras" ]] || { echo "extras.tar must contain a top-level extras/ directory" >&2; exit 1; }

mnt=$(hdiutil attach -plist -nobrowse -imagekey diskimage-class=CRawDiskImage "$image" |
  grep -A1 '<key>mount-point</key>' | grep -o '<string>.*</string>' | sed 's/<[^>]*>//g' | head -1)
[[ -n "$mnt" ]] || { echo "attach failed" >&2; exit 1; }
trap 'hdiutil detach "$mnt" >/dev/null 2>&1 || hdiutil detach -force "$mnt" >/dev/null 2>&1 || true' EXIT
mdutil -i off "$mnt" >/dev/null 2>&1 || true

for dir in "$work"/extras/*/; do
  name="$(basename "$dir")"
  mkdir -p "$mnt/$name"
  for file in "$dir"*; do
    [[ -f "$file" ]] && ditto --nohfsCompression "$file" "$mnt/$name/$(basename "$file")"
  done
  shasum -a 256 "$mnt/$name"/*
done
sync
ls -la "$mnt"
