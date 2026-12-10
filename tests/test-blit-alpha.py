#!/usr/bin/env python3
"""Verify premultiplied BGRA source-over compositing for framebuffer layers."""
from pathlib import Path
import subprocess, tempfile

root=Path(__file__).resolve().parents[1]
code=r"""
#include <cassert>
#include <cstdint>
#include <cstring>
#include "B2LBlit.h"

static void pixel(uint8_t *p,uint8_t b,uint8_t g,uint8_t r,uint8_t a){
    p[0]=b;p[1]=g;p[2]=r;p[3]=a;
}
static void expect(const uint8_t *p,uint8_t b,uint8_t g,uint8_t r,uint8_t a){
    assert(p[0]==b&&p[1]==g&&p[2]==r&&p[3]==a);
}
int main(){
    uint8_t src[8],dst[8];
    pixel(src,1,2,3,255);pixel(src+4,4,5,6,255);
    assert(b2l_opaque_bgra(src,sizeof(src),2,1,8,0));
    pixel(src+4,4,5,6,128);
    assert(!b2l_opaque_bgra(src,sizeof(src),2,1,8,0));
    assert(!b2l_opaque_bgra(src,7,2,1,8,0));
    pixel(src,64,32,0,128);       // premultiplied half-alpha blue/green
    pixel(src+4,200,100,50,0);    // transparent: must not expose RGB garbage
    pixel(dst,20,40,60,255);
    pixel(dst+4,10,20,30,255);
    assert(b2l_blit(dst,sizeof(dst),2,1,8,src,sizeof(src),2,1,8,0,0,0,0,0,2,1));
    expect(dst,74,52,30,255);     // src + dst * (1 - alpha)
    expect(dst+4,10,20,30,255);  // alpha zero preserves background

    // Opaque source remains a byte-exact fast-path replacement.
    pixel(src,1,2,3,255);
    assert(b2l_blit(dst,sizeof(dst),2,1,8,src,sizeof(src),2,1,8,0,0,0,0,0,1,1));
    expect(dst,1,2,3,255);

    // Scaled path must use the same source-over rule.
    pixel(src,64,32,0,128);
    pixel(dst,20,40,60,255);
    assert(b2l_blit_scaled(dst,sizeof(dst),2,1,8,src,sizeof(src),2,1,8,0,
                           2,1,0,0,0,0,1,1));
    expect(dst,74,52,30,255);
}
"""
with tempfile.TemporaryDirectory(prefix="b2l-blit-alpha-") as td:
    src=Path(td)/"test.cpp"; exe=Path(td)/"test"
    src.write_text(code)
    subprocess.run(["clang++","-std=c++17","-O1","-Wall","-Wextra","-Werror",
                    "-fsanitize=address,undefined","-I",
                    str(root/"xnu-overlay/iokit/Kernel/arm"),str(src),"-o",str(exe)],check=True)
    subprocess.run([str(exe)],check=True)
print("PASS: BGRA premultiplied alpha, transparent pixels, opaque copy and scaled compositing")
