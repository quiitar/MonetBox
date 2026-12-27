#!/usr/bin/env python3
"""Generate the Unicode 15.0.0 subset needed for exact NFC/name validation.

Offline/reproducible with Python 3.12 (unicodedata 15.0.0), matching the
reference community catalog's preview-v1 Python version. No source downloaded.
Generated data is explicitly marked as modified/extracted Unicode data.
"""
from pathlib import Path
import unicodedata as u

if u.unidata_version != '15.0.0':
    raise SystemExit(f'Expected Unicode 15.0.0, got {u.unidata_version}')

NOTICE = '''// GENERATED FILE — regenerate with tool/theme_studio/generate_theme_unicode_data.py.
// Modified/extracted data from Unicode Character Database 15.0.0 via
// Python unicodedata (canonical decomposition, combining classes, composition,
// category C and line/paragraph separator ranges, and whitespace ranges).
// Copyright © 1991-2022 Unicode, Inc. All rights reserved.
// Distributed under the Terms of Use in https://www.unicode.org/copyright.html.
//
// Permission is hereby granted, free of charge, to any person obtaining a
// copy of the Unicode data files and any associated documentation (the
// "Data Files") or Unicode software and any associated documentation (the
// "Software") to deal in the Data Files or Software without restriction,
// including without limitation the rights to use, copy, modify, merge,
// publish, distribute, and/or sell copies of the Data Files or Software,
// and to permit persons to whom the Data Files or Software are furnished
// to do so, provided that either (a) this copyright and permission notice
// appear with all copies of the Data Files or Software, or (b) this copyright
// and permission notice appear in associated Documentation.
//
// THE DATA FILES AND SOFTWARE ARE PROVIDED "AS IS", WITHOUT WARRANTY OF
// ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES
// OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT
// OF THIRD PARTY RIGHTS. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR HOLDERS
// INCLUDED IN THIS NOTICE BE LIABLE FOR ANY CLAIM, OR ANY SPECIAL INDIRECT
// OR CONSEQUENTIAL DAMAGES, OR ANY DAMAGES WHATSOEVER RESULTING FROM LOSS
// OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR
// OTHER TORTIOUS ACTION, ARISING OUT OF OR IN CONNECTION WITH THE USE OR
// PERFORMANCE OF THE DATA FILES OR SOFTWARE.
//
// Except as contained in this notice, the name of a copyright holder shall
// not be used in advertising or otherwise to promote the sale, use or other
// dealings in these Data Files or Software without prior written authorization
// of the copyright holder.

part of 'theme_text.dart';

// dart format off
'''


def ranges(values):
    start = previous = None
    for code in values:
        if start is None:
            start = previous = code
        elif code == previous + 1:
            previous = code
        else:
            yield (start, previous)
            start = previous = code
    if start is not None:
        yield (start, previous)


def hx(code):
    return f'0x{code:x}'


lines = [NOTICE]
decompositions = {}
compositions = {}
for i in range(0x110000):
    raw = u.decomposition(chr(i))
    if raw and not raw.startswith('<'):
        parts = [int(x, 16) for x in raw.split()]
        decompositions[i] = parts
        if len(parts) == 2 and u.normalize('NFC', ''.join(map(chr, parts))) == chr(i):
            compositions[(parts[0] << 21) | parts[1]] = i

lines.append('const _decompositions = <int, List<int>>{')
for code, parts in decompositions.items():
    lines.append(f'  {hx(code)}: [{", ".join(map(hx, parts))}],')
lines.append('};\n\nconst _compositionPairs = <int, int>{')
for key, value in sorted(compositions.items()):
    lines.append(f'  {hx(key)}: {hx(value)},')
lines.append('};\n\nconst _combiningClasses = <int, int>{')
for i in range(0x110000):
    ccc = u.combining(chr(i))
    if ccc:
        lines.append(f'  {hx(i)}: {ccc},')
lines.append('};')

for name, predicate in [
    ('_forbiddenRanges', lambda ch: u.category(ch).startswith('C') or u.category(ch) in ('Zl', 'Zp')),
    ('_spaceRanges', str.isspace),
]:
    lines.append(f'\nconst {name} = <int>[')
    for start, end in ranges(i for i in range(0x110000) if predicate(chr(i))):
        lines.append(f'  {hx(start)}, {hx(end)},')
    lines.append('];')

lines.append('// dart format on\n')
out = Path(__file__).resolve().parents[2] / 'lib/services/theme_studio/theme_unicode_data.dart'
out.write_text('\n'.join(lines), encoding='utf-8')
print(f'{out.name}: {len(decompositions)} decompositions, {len(compositions)} compositions; Unicode {u.unidata_version}')
