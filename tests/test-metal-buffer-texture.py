#!/usr/bin/env python3
"""Host regression test for the Metal buffer-backed texture bounds checks."""
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SOURCE = (ROOT / "userspace/metal/scion/hakiosmetal_air.m").read_text()


def extract(signature: str) -> str:
    start = SOURCE.index(signature)
    brace = SOURCE.index("{", start)
    end = SOURCE.index("\n}\n", brace) + 2
    return SOURCE[start:end]


helpers = "\n\n".join((
    extract("static bool\nb2l_buffer_texture_range_valid"),
    extract("static unsigned\nb2l_metal_pixel_bytes"),
))

harness = r"""
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
""" + helpers + r"""

#define CHECK(expr) do { if (!(expr)) { \
    fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #expr); return 1; \
} } while (0)

int main(void)
{
    /* A tightly packed RGBA image and a padded image are both valid. */
    CHECK(b2l_buffer_texture_range_valid(4096, 0, 64, 16, 16, 4));
    CHECK(b2l_buffer_texture_range_valid(4096, 128, 80, 16, 16, 4));
    CHECK(b2l_buffer_texture_range_valid(32, 0, 4, 4, 2, 1));
    CHECK(b2l_buffer_texture_range_valid(24, 0, 8, 4, 3, 2));

    /* Reject incomplete final rows, short pitches and invalid dimensions. */
    CHECK(!b2l_buffer_texture_range_valid(63, 0, 16, 4, 4, 4));
    CHECK(!b2l_buffer_texture_range_valid(128, 0, 15, 4, 4, 4));
    CHECK(!b2l_buffer_texture_range_valid(128, 129, 16, 4, 1, 4));
    CHECK(!b2l_buffer_texture_range_valid(128, 0, 16, 4, 0, 4));
    CHECK(!b2l_buffer_texture_range_valid(128, 0, 16, 0, 4, 4));
    CHECK(!b2l_buffer_texture_range_valid(128, 0, 16, 4, 4, 0));
    CHECK(!b2l_buffer_texture_range_valid(0, 0, 16, 4, 4, 4));

    /* Arithmetic-overflow inputs must be refused, never wrap into the buffer. */
    CHECK(!b2l_buffer_texture_range_valid(SIZE_MAX, 0, 16, SIZE_MAX, 2, 4));
    CHECK(!b2l_buffer_texture_range_valid(SIZE_MAX, SIZE_MAX - 4, SIZE_MAX, 1, 2, 4));

    /* Known Apple pixel formats: 8-, 16-, 32- and 64-bit texels. */
    CHECK(b2l_metal_pixel_bytes(10) == 1);   /* R8Unorm */
    CHECK(b2l_metal_pixel_bytes(30) == 2);   /* LA08 */
    CHECK(b2l_metal_pixel_bytes(80) == 4);   /* BGRA8 */
    CHECK(b2l_metal_pixel_bytes(115) == 8);
    CHECK(b2l_metal_pixel_bytes(55) == 4);
    CHECK(b2l_metal_pixel_bytes(105) == 8);
    CHECK(b2l_metal_pixel_bytes(125) == 16);
    CHECK(b2l_metal_pixel_bytes(0) == 0);
    CHECK(b2l_metal_pixel_bytes(999) == 0);

    puts("B2L Metal buffer-texture bounds: PASS");
    return 0;
}
"""

cc = shutil.which("clang") or shutil.which("cc")
if not cc:
    raise SystemExit("clang or cc is required")
with tempfile.TemporaryDirectory(prefix="b2l-metal-buftex-") as tmp:
    source = Path(tmp) / "test.c"
    binary = Path(tmp) / "test"
    source.write_text(harness)
    subprocess.run([cc, "-std=c11", "-O2", "-Wall", "-Wextra", "-Werror",
                    str(source), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
