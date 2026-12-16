#!/usr/bin/env python3
import re,subprocess,sys,tempfile
from pathlib import Path
r=Path(__file__).resolve().parents[1]
header=r/'xnu-overlay/bsd/kern/b2l_springboard_payload.h'
wall=r/'userspace/wallpaper/fond-proprietaire.jpg'
if not wall.exists():
    data=bytes(int(x,16) for x in re.findall(r'0x([0-9a-fA-F]{2})',header.read_text()))
    wall.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory() as td:
        old=Path(td)/'old.dylib'
        old.write_bytes(data)
        subprocess.run(['segedit',str(old),'-extract','__DATA','__b2l_wall',str(wall)],check=True)
    print('wallpaper recovered:',wall.stat().st_size,'bytes')
subprocess.run([sys.executable,str(r/'scripts/build-springboard-dylib.py'),'--output',str(header)],check=True)
