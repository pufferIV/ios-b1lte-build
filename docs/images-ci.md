# SYSTEM and USERDATA images from CI

Workflow: Build SYSTEM and USERDATA images (build-images.yml, manual dispatch, macos-26-intel).

Inputs: ipsw_build (default 23G90), ipsw_url (optional), extras_release (optional tag holding extras.tar), publish.

Output: a release named images-beyond2lte-RUNID with zstd parts of at most 1900 MiB, SHA256SUMS-raw.txt, SHA256SUMS-parts.txt and MANIFEST.txt.

Download all assets of the release on the PC, then:

    cat userdata.img.zst.part-* | zstd -d > userdata.img
    cat system.img.zst.part-* | zstd -d > system.img
    sha256sum -c SHA256SUMS-raw.txt

system.img is exactly the SYSTEM partition size (5976883200 bytes). userdata.img is the 32 GiB iOS root and is written to USERDATA, which is larger.

extras.tar layout: a top-level extras/ directory holding one subdirectory per target directory, for example extras/b2l-wifi/ with the firmware from the phone vendor partition, and extras/<gpu-libs-dir>/. Each is copied to /<subdirectory>/ in system.img.

Without extras_release the SYSTEM image has no Wi-Fi/Bluetooth firmware and no GPU libraries.

Flash with tools/flash-kit/flash-images.sh, BOOT last.
