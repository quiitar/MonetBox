#!/usr/bin/env python3
"""Offline regression tests of the exact verifier CLI used in release CI."""

import pathlib
import subprocess
import sys
import unittest

SCRIPT = pathlib.Path(__file__).with_name("verify-apk-signer.py")
PIN = "a" * 64
OTHER = "b" * 64


def certificate(label, digest=PIN):
    return f"{label} certificate DN: CN=Fixture\n{label} certificate SHA-256 digest: {digest}\n"


def report(*certs, count=1, scheme="v3"):
    return ("Verifies\n"
            f"Verified using {scheme} scheme (APK Signature Scheme {scheme}): true\n"
            f"Number of signers: {count}\n" + "".join(certs))


class ApkSignerReportTest(unittest.TestCase):
    def invoke(self, text, pin=PIN):
        return subprocess.run([sys.executable, str(SCRIPT), pin], input=text,
                              capture_output=True, text=True, check=False)

    def test_known_single_signer_formats(self):
        for label in ("Signer #1", "V1 Signer:", "V2 Signer:", "V3.0 Signer:",
                      "V3.0 Signer: (minSdkVersion=28, maxSdkVersion=2147483647)"):
            with self.subTest(label=label):
                result = self.invoke(report(certificate(label, PIN.upper())))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(PIN, result.stdout)

    def test_source_stamp_is_not_app_signer(self):
        for label in ("Source Stamp Signer", "Source Stamp Signer:"):
            self.assertEqual(self.invoke(report(certificate("V3.0 Signer:"),
                                                 certificate(label, OTHER))).returncode, 0)
            self.assertNotEqual(self.invoke(report(certificate(label))).returncode, 0)

    def test_wrong_signer_and_bad_pin(self):
        result = self.invoke(report(certificate("V3.0 Signer:", OTHER)))
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(OTHER, result.stderr)  # Only public fingerprint diagnostic.
        self.assertNotEqual(self.invoke(report(certificate("Signer #1")), "bad").returncode, 0)

    def test_no_success_or_signer_count(self):
        for text in ("", "DOES NOT VERIFY\n",
                     certificate("Signer #1"),
                     "Verifies\n" + certificate("Signer #1"),
                     report(certificate("Signer #1"), count=0),
                     report(certificate("Signer #1"), count=2),
                     report(certificate("Signer #1")) + "Number of signers: 1\n"):
            self.assertNotEqual(self.invoke(text).returncode, 0)

    def test_do_not_accept_extra_or_unknown_signers(self):
        for extra in (certificate("Signer #2", OTHER),
                      certificate("Signer #2", PIN),
                      certificate("V3.0 Signer:", PIN),
                      certificate("V2 Signer #2:", OTHER),
                      certificate("Unknown Signer:", PIN),
                      certificate("Signer (minSdkVersion=24, maxSdkVersion=32)", PIN),
                      "Signer #2 certificate DN: CN=Unknown\n"):
            self.assertNotEqual(self.invoke(report(certificate("Signer #1"), extra)).returncode, 0)

    def test_no_rotation_or_hybrid(self):
        for text in (report(certificate("V3.0 Signer:"), scheme="v3.1"),
                     report(certificate("V3.0 Signer:"), scheme="v3.2"),
                     report(certificate("V3.1 Signer:", PIN)),
                     report(certificate("V3.0 Signer:"), certificate("V3.1 Signer:", PIN)),
                     report(certificate("V3.2 Hybrid Classical Signer:", PIN))):
            self.assertNotEqual(self.invoke(text).returncode, 0)

    def test_reject_malformed_or_wrong_field(self):
        for text in (report(certificate("Signer #1", "short")),
                     report(certificate("Signer #1", "z" * 64)),
                     report("Signer #1 certificate DN: CN=Fixture\n"
                            "V3.0 Signer: certificate SHA-256 digest: " + PIN + "\n"),
                     report("Signer #1 certificate DN: CN=Fixture\n"
                            "Signer #1 public key SHA-256 digest: " + PIN + "\n"),
                     report("Signer #1 certificate SHA-256 digest: " + PIN + "\n")):
            self.assertNotEqual(self.invoke(text).returncode, 0)


if __name__ == "__main__":
    unittest.main()
