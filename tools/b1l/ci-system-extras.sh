#!/bin/bash
set -euo pipefail
tags=${1:?release tags holding extras.tar, separated by spaces}
root="${B2L_ROOT:?B2L_ROOT is not set}"
image="$root/out/system/b1l-system.img"
[[ -f "$image" ]] || { echo "missing $image" >&2; exit 1; }

work="$(mktemp -d)"
for tag in $tags; do
  mkdir -p "$work/$tag"
  for try in 1 2 3 4 5; do
    gh release download "$tag" --repo "${GITHUB_REPOSITORY:?}" --pattern '*.tar' --dir "$work/$tag" && break
    [[ $try -lt 5 ]] || exit 1
    sleep 20
  done
  for t in "$work/$tag"/*.tar; do tar -xf "$t" -C "$work/$tag"; done
  [[ -d "$work/$tag/extras" ]] || { echo "extras.tar of $tag must contain a top-level extras/ directory" >&2; exit 1; }
done

mnt=$(hdiutil attach -plist -nobrowse -imagekey diskimage-class=CRawDiskImage "$image" |
  python3 -c 'import plistlib,sys; p=plistlib.loads(sys.stdin.buffer.read()); print(next((e["mount-point"] for e in p.get("system-entities", []) if e.get("mount-point")), ""))')
[[ -n "$mnt" ]] || { echo "attach failed" >&2; exit 1; }
trap 'hdiutil detach "$mnt" >/dev/null 2>&1 || hdiutil detach -force "$mnt" >/dev/null 2>&1 || true' EXIT
mdutil -i off "$mnt" >/dev/null 2>&1 || true

for tag in $tags; do
  for dir in "$work/$tag"/extras/*/; do
    name="$(basename "$dir")"
    mkdir -p "$mnt/$name"
    for file in "$dir"*; do
      [[ -f "$file" ]] && ditto --nohfsCompression "$file" "$mnt/$name/$(basename "$file")"
    done
    shasum -a 256 "$mnt/$name"/*
  done
done
sync
ls -la "$mnt"
