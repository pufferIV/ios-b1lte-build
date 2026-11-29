#!/usr/bin/env python3
import sys
from pathlib import Path

CONF_BY_PREFIX = (
    ('bsd/', 'bsd/conf/files'),
    ('iokit/', 'iokit/conf/files'),
    ('libkern/', 'libkern/conf/files'),
    ('osfmk/arm64/', 'osfmk/conf/files.arm64'),
    ('osfmk/', 'osfmk/conf/files'),
)
CONF_FILES = sorted({conf for _, conf in CONF_BY_PREFIX} | {'security/conf/files', 'pexpert/conf/files', 'san/conf/files'})
SOURCE_SUFFIXES = ('.c', '.cpp', '.s', '.S')


def conf_for(relative):
    for prefix, conf in CONF_BY_PREFIX:
        if relative.startswith(prefix):
            return conf
    return None


def condition(relative):
    if relative.startswith('iokit/') and relative.endswith('.cpp'):
        return 'optional iokitcpp b2l'
    return 'optional b2l'


def main():
    if len(sys.argv) != 3:
        raise SystemExit('usage: ensure-b2l-sources.py OVERLAY_DIR XNU_DIR')
    overlay = Path(sys.argv[1]).resolve()
    xnu = Path(sys.argv[2]).resolve()
    listed = ''
    for conf in CONF_FILES:
        path = xnu / conf
        if path.is_file():
            listed += path.read_text()
    added = {}
    for source in sorted(overlay.rglob('*')):
        if not source.is_file() or source.suffix not in SOURCE_SUFFIXES:
            continue
        relative = source.relative_to(overlay).as_posix()
        if relative in listed:
            continue
        conf = conf_for(relative)
        if conf is None:
            raise SystemExit(f'no conf/files rule for {relative}')
        if not (xnu / relative).is_file():
            raise SystemExit(f'{relative} is in the overlay but missing from the XNU tree')
        added.setdefault(conf, []).append(f'{relative}\t{condition(relative)}')
    for conf, lines in added.items():
        path = xnu / conf
        text = path.read_text()
        if not text.endswith('\n'):
            text += '\n'
        path.write_text(text + '\n'.join(lines) + '\n')
        for line in lines:
            print(f'{conf}: {line}')
    print(f'{sum(len(v) for v in added.values())} source(s) registered')


main()
