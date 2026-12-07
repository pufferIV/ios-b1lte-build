# Build SYSTEM without rebuilding USERDATA

Use the GitHub Actions workflow **Build B2L SYSTEM only (preserve USERDATA)** when the iOS root volume already exists on the phone or in a local backup.

It builds only `system.img` for the Samsung Galaxy S10+ SM-G975F (`beyond2lte`). It does not call `build-ios-root.sh`, does not create `userdata.img`, and does not write to any phone partition.

## Supply the existing root header

The SYSTEM cache initializer needs only the first 4096 bytes of the existing root image. It does not need the remaining USERDATA bytes.

From WSL, if the existing image is at `/mnt/c/S10-Transfer/userdata.img`:

```bash
head -c 4096 /mnt/c/S10-Transfer/userdata.img | base64 -w0
```

Copy the one-line output into the workflow input `root_header_b64`. Do not upload the full USERDATA image. If the file is elsewhere, change only that path.

## Optional SYSTEM extras

The optional `extras_release` input accepts one or more GitHub release tags containing an `extras.tar` archive. Each archive must contain a top-level `extras/` directory. Its immediate subdirectories are copied into the SYSTEM volume root; for example, `extras/b2l-wifi/fw.bin` becomes `/b2l-wifi/fw.bin`.

Leave this input empty if no extra libraries or firmware are being added.

## Output and safety

The workflow uploads `b2l-system-only` with `system.img`, SHA-256 and a manifest. It does not publish a release or flash the phone. The existing **Build SYSTEM and USERDATA images** workflow remains for a complete first-time image build; do not use it when USERDATA must be preserved.


## Build the BOOT image from the two build artifacts

For the kernel hotfix, run these workflows on the same repository:

1. **Build B2L XNU kernel** — select this branch; it builds the XNU overlay and uploads \`b2l-xnu-build\`.
2. **Build B2L UEFI firmware** — uploads \`b2l-uefi-firmware\`, including the FD, EFI loader and the three small packaging inputs.
3. **Package B2L BOOT image (no device writes)** — enter the numeric run IDs from steps 1 and 2. It downloads both artifacts, creates and verifies \`boot.img\`, and uploads \`b2l-boot-image\`.

The package workflow enforces the known beyond2lte BOOT partition ceiling (57,671,680 bytes). It does not flash the phone.

## Important SYSTEM warning

The SYSTEM-only workflow creates a fresh SYSTEM filesystem. It contains the native cache and persistent log region, plus only the extras explicitly selected in \`extras_release\`. It does not automatically copy the current phone's \`/b2l-wifi\` firmware or existing Metal libraries. Do not flash this image until every currently required SYSTEM extra has been included and verified. The Mali/frame-pacing kernel hotfix itself needs only a new BOOT image; it does not require replacing SYSTEM.
