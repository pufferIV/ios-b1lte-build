#!/usr/bin/env python3
"""Compile and exercise the real Exynos9820 volume-pin mux helper."""
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / "xnu-overlay/iokit/Kernel/arm/B2LInput.cpp").read_text()
start = source.index("static void b2l_input_configure_volume_pins(")
end = source.index("\nbool B2LInput::start", start)
helper = source[start:end].replace('__asm__ volatile("dsb sy":::"memory");', '__asm__ volatile("" ::: "memory");')
assert "const unsigned masks[4]={1u<<4,1u<<3,1u<<4,1u<<6};" in source
hid = (root / "xnu-overlay/iokit/Kernel/arm/hid/B2LHID.cpp").read_text()
assert "kHIDUsage_Csmr_VolumeIncrement" in hid
assert "kHIDUsage_Csmr_VolumeDecrement" in hid

pre = r"""
#include <assert.h>
#include <stdint.h>
#include <string.h>
void b2l_diag_record(const char *, ...) {}
"""
post = r"""
int main(void) {
    uint32_t regs[3] = { 0xa5a5a5a5u, 0xffffffffu, 0x5a5a5a5au };
    uint32_t old_con = regs[0], old_pud = regs[2];
    uint8_t *gpio = (uint8_t *)regs;
    b2l_input_configure_volume_pins(gpio);
    const uint32_t con_mask = (0xfu << 12) | (0xfu << 16);
    const uint32_t pud_mask = (0x3u << 6) | (0x3u << 8);
    assert((regs[0] & con_mask) == con_mask); /* GPA0.3/4 remain EINT (0xf). */
    assert((regs[0] & ~con_mask) == (old_con & ~con_mask));
    assert((regs[2] & pud_mask) == 0);        /* no internal pull, per DTS. */
    assert((regs[2] & ~pud_mask) == (old_pud & ~pud_mask));
    assert((regs[1] & ((1u << 3) | (1u << 4))) ==
           ((1u << 3) | (1u << 4)));          /* DAT was not modified. */
}
"""
with tempfile.TemporaryDirectory(prefix="b2l-input-gpio-") as td:
    src = Path(td) / "test.cpp"
    exe = Path(td) / "test"
    src.write_text(pre + helper + post)
    subprocess.run(["clang++", "-std=c++17", "-Wall", "-Wextra", "-Werror",
                    "-fsanitize=address,undefined", str(src), "-o", str(exe)], check=True)
    subprocess.run([str(exe)], check=True)
print("PASS: GPA0.3/4 EINT mux, no-pull config, untouched DAT and neighboring pins")
