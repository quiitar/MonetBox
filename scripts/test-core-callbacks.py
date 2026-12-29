#!/usr/bin/env python3
"""Exercise the CI CLI with representative dexdump output and APK/AAB layouts."""
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest
import zipfile

SCRIPT = pathlib.Path(__file__).with_name('check-core-callbacks.py')
LIBBOX = 'Lio/nekohasekai/libbox/'
OWNER = f'invoke-interface {{v0}}, {LIBBOX}PlatformInterface;.findConnectionOwner:(ILjava/lang/String;)I'
HANDLER = lambda receiver: f'invoke-static {{v0, v1, v2}}, {LIBBOX}Bridge;.dispatch:({receiver}ILjava/nio/ByteBuffer;)[B'
A = LIBBOX + 'PlatformInterface;'
B = LIBBOX + 'OtherInterface;'


def method(cls, name, *calls):
    return '\n'.join([f"  Class descriptor  : '{cls}'", f"    name          : '{name}'", '    insns size    : 12', *calls, ''])


class CoreCallbackCheck(unittest.TestCase):
    def run_check(self, entries, extension='apk', fail_dump=False):
        with tempfile.TemporaryDirectory() as temp:
            path = pathlib.Path(temp)
            # Keep archive extraction and subprocess streaming real; SDK is absent
            # from the offline checks job, so simulate only dexdump's text output.
            tool = path / 'dexdump'
            tool.write_text('#!/bin/sh\ncat "$2"\n' + ('exit 1\n' if fail_dump else ''))
            tool.chmod(0o755)
            archive = path / f'candidate.{extension}'
            with zipfile.ZipFile(archive, 'w') as z:
                for name, body in entries.items():
                    z.writestr(name, body)
            return subprocess.run([sys.executable, str(SCRIPT), str(archive)],
                                  env={**os.environ, 'PATH': str(path) + os.pathsep + os.environ['PATH']},
                                  capture_output=True, text=True, check=False)

    def assert_rejected(self, entries, message, **kwargs):
        result = self.run_check(entries, **kwargs)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(message, result.stdout + result.stderr)

    def test_unmerged_owner_and_distinct_forwarders_in_multidex(self):
        result = self.run_check({'classes.dex': method(LIBBOX+'Bridge;', 'owner', OWNER),
                                 'classes2.dex': method('Lx/A;', 'a', HANDLER(A)) + method('Lx/B;', 'b', HANDLER(B))})
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_aab_base_dex_layout(self):
        result = self.run_check({'base/dex/classes.dex': method(LIBBOX+'Bridge;', 'owner', OWNER, HANDLER(A))}, extension='aab')
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_owner_merged_with_application_code(self):
        self.assert_rejected({'classes.dex': method('La/b;', 'merged', OWNER, HANDLER(A))}, 'outside libbox')

    def test_shared_forwarder_is_rejected(self):
        self.assert_rejected({'classes.dex': method(LIBBOX+'Bridge;', 'owner', OWNER),
                              'classes2.dex': method('La/b;', 'merged', HANDLER(A), HANDLER(B))}, 'shared forwarder')

    def test_no_owner_or_no_handlers_fails_closed(self):
        self.assert_rejected({'classes.dex': method('La/b;', 'a', HANDLER(A))}, 'findConnectionOwner')
        self.assert_rejected({'classes.dex': method(LIBBOX+'Bridge;', 'owner', OWNER)}, 'bridge handlers')

    def test_modified_utf8_literal_does_not_break_disassembly(self):
        # DEX strings are MUTF-8: encoded NUL and UTF-16 surrogate pairs are
        # not valid ordinary UTF-8. Both can occur in real dexdump output.
        body = method(LIBBOX+'Bridge;', 'owner', 'const-string literal',
                      OWNER, HANDLER(A)).encode('ascii')
        body = body.replace(b'literal', b'\xc0\x80\xed\xa0\xbd\xed\xb8\x80')
        result = self.run_check({'classes.dex': body})
        self.assertEqual(result.returncode, 0, result.stderr + result.stdout)

    def test_modified_utf8_never_hides_merged_callback(self):
        body = method('La/b;', 'merged', 'const-string literal',
                      OWNER, HANDLER(A)).encode('ascii')
        body = body.replace(b'literal', b'\xc0\x80')
        self.assert_rejected({'classes.dex': body}, 'outside libbox')

    def test_modified_utf8_receiver_names_do_not_hide_shared_forwarder(self):
        # Preserve *distinct* raw receiver descriptors even when their MUTF-8
        # byte sequences cannot be decoded by Python's UTF-8 codec.
        body = method(LIBBOX+'Bridge;', 'owner', OWNER, HANDLER(A)) + method(
            'La/b;', 'merged', HANDLER('La/RECEIVER1;'), HANDLER('La/RECEIVER2;'))
        body = body.encode('ascii').replace(b'RECEIVER1', b'\xed\xa0\xbd\xed\xb8\x80').replace(
            b'RECEIVER2', b'\xed\xa0\xbd\xed\xb8\x81')
        self.assert_rejected({'classes.dex': body}, 'shared forwarder')

    def test_no_dex_does_not_pass(self):
        self.assert_rejected({'AndroidManifest.xml': ''}, 'no DEX')

    def test_dexdump_failure_does_not_pass(self):
        self.assert_rejected({'classes.dex': method(LIBBOX+'Bridge;', 'owner', OWNER, HANDLER(A))}, 'dexdump failed', fail_dump=True)


if __name__ == '__main__':
    unittest.main()
