#!/usr/bin/env bash
# Rebuild an external, disposable beyond2lte firmware tree with the XNU app.
set -euo pipefail
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
: "${WORKSPACE:?Set WORKSPACE to the disposable prepared Mu-Silicium tree}"
"$repo_root/scripts/build-efi.sh"
loader="$WORKSPACE/Build/B2LXnu/RELEASE_CLANGPDB/AARCH64/XnuLoader.efi"
board="${B2L_BOARD:-beyond2lte}"
export B2L_BOARD="$board"
touch_options=()
if [[ "${B2L_ENABLE_TOUCH:-0}" == 1 ]]; then touch_options+=(--enable-touch); fi
# Expand safely when the array is empty under bash 3.2's set -u.
"${PYTHON_COMMAND:-python3}" "$repo_root/scripts/prepare-boot-firmware.py" \
  --mu "$WORKSPACE" --loader "$loader" \
  --loader-guid 92742D9E-1A4F-42F8-9DC9-53895297B2F4 ${touch_options[@]+"${touch_options[@]}"}
# Keep PACKAGES_PATH limited to directories that actually exist. The
# pinned Mu-Silicium ACPI submodule is an empty mount point; the board workflow
# stages the S5E9820 source overlay under Silicium-ACPI/SoCs/Samsung.
package_roots=(
  "$WORKSPACE/Platforms/Samsung"
  "$WORKSPACE/Common/Mu"
  "$WORKSPACE/Common/Mu_OEM_Sample"
  "$WORKSPACE/Silicon/Samsung"
  "$WORKSPACE/Silicon/Silicium"
  "$WORKSPACE/Silicium-ACPI"
  "$WORKSPACE/Silicium-ACPI/SoCs/Samsung"
)
valid_package_roots=()
for package_root in "${package_roots[@]}"; do
  [[ -d "$package_root" ]] && valid_package_roots+=("$package_root")
done
if [[ -n "${PACKAGES_PATH:-}" ]]; then
  IFS=: read -r -a inherited_package_roots <<< "$PACKAGES_PATH"
  for package_root in "${inherited_package_roots[@]}"; do
    [[ -d "$package_root" ]] && valid_package_roots+=("$package_root")
  done
fi
(("${#valid_package_roots[@]}" > 0)) || { echo "No valid EDK II package roots found" >&2; exit 1; }
export PACKAGES_PATH="$(IFS=:; echo "${valid_package_roots[*]}")"
printf 'EDK II PACKAGES_PATH entries:\n%s\n' "${valid_package_roots[@]}"
export DSC_PATH="${board}Pkg/${board}.dsc"
exec "$repo_root/scripts/build-efi.sh" \
  -D FD_BASE=0xC9000000 -D FD_SIZE=0x400000 -D FD_BLOCKS=0x400 \
  -D ENABLE_SECUREBOOT=0 -D DEVICE_MODEL=0 "$@"
