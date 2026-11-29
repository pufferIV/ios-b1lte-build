#!/bin/bash
set -euo pipefail
. "$(dirname "${BASH_SOURCE[0]}")/board.sh"
root="${B2L_ROOT:?B2L_ROOT is not set}"
userdata="$root/out/ipsw/ios26-userdata.hfs.img"
system="$root/out/system/b1l-system.img"
dist="$root/out/dist"
part_size=1900m

b2l_need B2L_SYSTEM_BYTES B2L_USERDATA_BYTES
[[ -f "$userdata" && -f "$system" ]] || { echo "missing image" >&2; exit 1; }

user_bytes=$(b2l_size "$userdata")
system_bytes=$(b2l_size "$system")
[[ "$system_bytes" -eq "$B2L_SYSTEM_BYTES" ]] || { echo "system.img is $system_bytes bytes, partition is $B2L_SYSTEM_BYTES" >&2; exit 1; }
[[ "$user_bytes" -le "$B2L_USERDATA_BYTES" ]] || { echo "userdata.img is larger than the partition" >&2; exit 1; }
(( user_bytes % 4194304 == 0 )) || { echo "userdata.img is not 4 MiB aligned" >&2; exit 1; }

rm -rf "$dist"
mkdir -p "$dist"
user_sha=$(b2l_sha256 "$userdata")
system_sha=$(b2l_sha256 "$system")
printf '%s  userdata.img\n%s  system.img\n' "$user_sha" "$system_sha" > "$dist/SHA256SUMS-raw.txt"

for pair in "userdata:$userdata" "system:$system"; do
  name=${pair%%:*}
  file=${pair#*:}
  zstd -T0 -3 -q -c "$file" | split -a 2 -b "$part_size" - "$dist/$name.img.zst.part-"
done
(cd "$dist" && for f in *.part-*; do echo "$(b2l_sha256 "$f")  $f"; done) > "$dist/SHA256SUMS-parts.txt"

{
  echo "board: $B2L_BOARD ($B2L_MODEL)"
  echo "ipsw build: ${IPSW_BUILD:-unknown}"
  echo "source commit: ${GITHUB_SHA:-unknown}"
  echo "userdata.img: $user_bytes bytes, partition $B2L_USERDATA_BLK ($B2L_USERDATA_BYTES bytes)"
  echo "system.img: $system_bytes bytes, partition $B2L_SYSTEM_BLK ($B2L_SYSTEM_BYTES bytes)"
  cat "$dist/SHA256SUMS-raw.txt"
  echo
  echo "reassemble on the PC:"
  echo "  cat userdata.img.zst.part-* | zstd -d > userdata.img"
  echo "  cat system.img.zst.part-* | zstd -d > system.img"
  echo "  sha256sum -c SHA256SUMS-raw.txt"
} > "$dist/MANIFEST.txt"
cat "$dist/MANIFEST.txt"
ls -l "$dist"

if [[ "${PUBLISH:-true}" == true ]]; then
  tag="images-$B2L_BOARD-${GITHUB_RUN_ID:?}"
  gh release create "$tag" --repo "${GITHUB_REPOSITORY:?}" --target "${GITHUB_SHA:?}" \
    --title "$B2L_BOARD images, run $GITHUB_RUN_ID" --notes-file "$dist/MANIFEST.txt"
  gh release upload "$tag" --repo "$GITHUB_REPOSITORY" --clobber "$dist"/*
  echo "published release $tag"
fi
