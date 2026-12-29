#!/usr/bin/env python3
"""Reject R8-merged libbox callbacks in a compiled release APK/AAB.

Backport of Leadaxe/LxBox 9f13e8bfff and 15de87c9e4. Android 8 JIT
miscompiles the merged callback method and loses the connection owner.
This check is always strict, including shared synthetic forwarders.
"""
import argparse
import os
import re
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path

LIBBOX = b'Lio/nekohasekai/libbox/'
OWNER = LIBBOX + b'PlatformInterface;.findConnectionOwner:'
# Bridge handler: (receiver, method number, byte buffer) -> byte array.
HANDLER = re.compile(
    rb'invoke-static.*?(L[\w/$\x80-\xff-]+;)\.([\w$<>\x80-\xff-]+):\((L[\w/$\x80-\xff-]+;)ILjava/nio/ByteBuffer;\)\[B')
DEX_ENTRY = re.compile(r'(?:[^/]+/dex/)?classes(?:[2-9]|[1-9]\d+)?\.dex')


def dexdump():
    found = shutil.which('dexdump')
    if found:
        return found
    for var in ('ANDROID_HOME', 'ANDROID_SDK_ROOT'):
        sdk = os.environ.get(var)
        if sdk:
            tools = [p for p in Path(sdk).glob('build-tools/*/dexdump') if os.access(p, os.X_OK)]
            if tools:
                return str(max(tools, key=lambda p: tuple(int(n) for n in re.findall(r'\d+', p.parent.name))))
    raise ValueError('dexdump not found; install Android SDK build-tools')


def methods(tool, dex):
    cls = name = None
    size, calls = 0, []
    # DEX strings use modified UTF-8 (including C0 80 for NUL and surrogate
    # pairs). dexdump can emit those bytes in literals/names. Parse its ASCII
    # structure as bytes so even distinct non-ASCII descriptors stay distinct.
    with subprocess.Popen([tool, '-d', str(dex)], stdout=subprocess.PIPE) as proc:
        for line in proc.stdout:
            if match := re.search(rb"Class descriptor\s+: '(.*)'", line):
                if size:
                    yield cls, name, size, calls
                cls, name, size, calls = match[1], None, 0, []
            elif match := re.match(rb"\s+name\s+: '(.*)'", line):
                if size:
                    yield cls, name, size, calls
                name, size, calls = match[1], 0, []
            elif match := re.match(rb'\s+insns size\s+: (\d+)', line):
                size = int(match[1])
            elif b'invoke-' in line:
                calls.append(line)
        if size:
            yield cls, name, size, calls
        if proc.wait() != 0:
            raise ValueError(f'dexdump failed reading {dex.name}')


def check(archive, tool):
    owners, shared, handlers = [], [], 0
    with tempfile.TemporaryDirectory() as tmp, zipfile.ZipFile(archive) as z:
        entries = [e for e in z.infolist() if DEX_ENTRY.fullmatch(e.filename)]
        if not entries:
            raise ValueError('no DEX entries found in release archive')
        for index, entry in enumerate(entries):
            dex = Path(tmp) / f'{index}.dex'
            with z.open(entry) as source, dex.open('wb') as target:
                shutil.copyfileobj(source, target)
            count = 0
            for cls, name, size, calls in methods(tool, dex):
                if cls is None or name is None:
                    raise ValueError('unexpected dexdump method format')
                count += 1
                if any(OWNER in call for call in calls):
                    owners.append((cls, name, size))
                receiver_types = {m[3] for call in calls if (m := HANDLER.search(call))}
                handlers += len(receiver_types)
                if len(receiver_types) > 1:
                    shared.append((cls, name, size, len(receiver_types)))
            if not count:
                raise ValueError(f'no code methods found in {entry.filename}')
            dex.unlink()
    bad = []
    if not owners:
        bad.append('PlatformInterface.findConnectionOwner not found; keep rules failed or core bridge changed')
    for cls, name, size in owners:
        label = (cls + name).decode('ascii', errors='backslashreplace')
        print(f'Core owner callback: {label}, {size} code units')
        if not cls.startswith(LIBBOX):
            bad.append(f'core callback outside libbox: {label}, {size} code units')
    if not handlers:
        bad.append('bridge handlers not found; update checker for core bridge changes')
    for cls, name, size, count in shared:
        label = (cls + name).decode('ascii', errors='backslashreplace')
        bad.append(f'shared forwarder ({count} receiver types): {label}, {size} code units')
    if bad:
        raise ValueError('\n'.join(bad))
    print(f'Core callback check passed: {len(owners)} owner callback(s), {handlers} handler occurrence(s)')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    args = parser.parse_args()
    try:
        check(args.archive, dexdump())
    except (ValueError, OSError, zipfile.BadZipFile) as exc:
        parser.exit(1, f'Core callback check failed: {exc}\n')


if __name__ == '__main__':
    main()
