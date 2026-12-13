#!/usr/bin/env python3
"""Host-test the exact framebuffer band compare and coalesced-copy helpers."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "xnu-overlay/iokit/Kernel/arm/B2LFramebuffer.cpp").read_text()
start = source.index("static bool\nb2l_ring_band_equal")
end = source.index("\nstatic void\nb2l_ring_stats", start)
helpers = source[start:end]

harness = r"""
#include <cassert>
#include <cstdint>
#include <cstring>
#include <vector>
#define B2L_RING_BAND_ROWS 32
static unsigned clean_calls;
static uintptr_t clean_start;
static size_t clean_length;
static void b2l_cache_clean_range(uintptr_t p, size_t n) {
    ++clean_calls; clean_start = p; clean_length = n;
}
""" + helpers + r"""
int main() {
    constexpr uint32_t height = 70, src_bpr = 24, dst_bpr = 32, row_bytes = 16;
    std::vector<uint8_t> src(height * src_bpr);
    std::vector<uint8_t> dst(height * dst_bpr, 0xee);
    for (uint32_t y = 0; y < height; ++y)
        for (uint32_t x = 0; x < row_bytes; ++x)
            src[y * src_bpr + x] = (uint8_t)(y * 3 + x);

    // Equality checks ignore stride padding and detect a single changed pixel.
    std::vector<uint8_t> row_a(src_bpr), row_b(dst_bpr, 0xee);
    memcpy(row_a.data(), src.data(), row_bytes);
    memcpy(row_b.data(), src.data(), row_bytes);
    assert(b2l_ring_band_equal(row_a.data(), row_b.data(), src_bpr, dst_bpr, row_bytes, 1));
    row_b[7] ^= 1;
    assert(!b2l_ring_band_equal(row_a.data(), row_b.data(), src_bpr, dst_bpr, row_bytes, 1));

    bool changed[3] = {true, true, false};
    bool valid[3] = {false, false, false};
    uint32_t copied = b2l_ring_copy_changed(src.data(), dst.data(), src_bpr,
        dst_bpr, row_bytes, height, 3, changed, valid);
    assert(copied == 2 && valid[0] && valid[1] && !valid[2]);
    assert(clean_calls == 1 && clean_start == (uintptr_t)dst.data());
    assert(clean_length == 64u * dst_bpr); // adjacent 32-row bands: one cache clean
    for (uint32_t y = 0; y < 64; ++y)
        assert(memcmp(dst.data() + y * dst_bpr, src.data() + y * src_bpr, row_bytes) == 0);
    assert(dst[64 * dst_bpr] == 0xee); // unchanged band remains untouched

    // Last partial band: only six rows are copied and cleaned.
    changed[0] = changed[1] = false; changed[2] = true;
    copied = b2l_ring_copy_changed(src.data(), dst.data(), src_bpr,
        dst_bpr, row_bytes, height, 3, changed, valid);
    assert(copied == 1 && valid[2]);
    assert(clean_calls == 2 && clean_start == (uintptr_t)(dst.data() + 64 * dst_bpr));
    assert(clean_length == 6u * dst_bpr);
    for (uint32_t y = 64; y < height; ++y)
        assert(memcmp(dst.data() + y * dst_bpr, src.data() + y * src_bpr, row_bytes) == 0);

    // No dirty bands must issue neither a copy nor a cache-maintenance call.
    changed[0] = changed[1] = changed[2] = false;
    copied = b2l_ring_copy_changed(src.data(), dst.data(), src_bpr,
        dst_bpr, row_bytes, height, 3, changed, valid);
    assert(copied == 0 && clean_calls == 2);
}
"""

with tempfile.TemporaryDirectory(prefix="b2l-framebuffer-ring-") as tmp:
    tmp = Path(tmp)
    src = tmp / "ring.cpp"
    binary = tmp / "ring-test"
    src.write_text(harness)
    subprocess.run(["clang++", "-std=c++17", "-O2", "-Wall", "-Wextra",
                    str(src), "-o", str(binary)], check=True)
    subprocess.run([str(binary)], check=True)
print("PASS: exact band compare, adjacent-run coalescing, partial final band, and no-op path")
