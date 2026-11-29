#!/usr/bin/env bash
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
xnu_path="${1:-${XNU_PATH:-$repo_root/xnu}}"
skip_list="${B2L_CONF_ONLY_PATCHES:-0104-b2l-mali-service-build.patch 0107-b2l-metal-accel-build.patch}"

applied=0
present=0
skipped=0
patches=("$repo_root"/patches/01*.patch)
last="${patches[${#patches[@]} - 1]}"
if git -C "$xnu_path" apply --check --reverse "$last" 2>/dev/null; then
  echo "late patches already present ($(basename "$last") is applied)"
  patches=()
fi
for patch in ${patches[@]+"${patches[@]}"}; do
  name="$(basename "$patch")"
  if git -C "$xnu_path" apply --check "$patch" 2>/dev/null; then
    git -C "$xnu_path" apply "$patch"
    echo "applied  $name"
    applied=$((applied + 1))
  elif git -C "$xnu_path" apply --check --reverse "$patch" 2>/dev/null; then
    echo "present  $name"
    present=$((present + 1))
  elif [[ " $skip_list " == *" $name "* ]]; then
    echo "skipped  $name (conf/files entries come from ensure-b2l-sources.py)"
    skipped=$((skipped + 1))
  else
    echo "CONFLICT $name" >&2
    exit 1
  fi
done
echo "late patches: $applied applied, $present already present, $skipped skipped"

python3 "$repo_root/scripts/ensure-b2l-sources.py" "$repo_root/xnu-overlay" "$xnu_path"
