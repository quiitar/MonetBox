#!/usr/bin/env python3
"""Check the sole APK signing certificate in a successful apksigner report.

Build Tools 37 uses scheme-qualified signer labels instead of the earlier
numbered labels. See the upstream apksig change:
https://android.googlesource.com/platform/tools/apksig/+/refs/tags/studio-2026.3.2-alpha01%5E1..refs/tags/studio-2026.3.2-alpha01/
Only single, non-rotated app signers are supported by this release policy.
The caller must separately require apksigner verification to exit successfully.
"""

import re
import sys

HEX_SHA256 = re.compile(r"[0-9a-fA-F]{64}")
APP_SIGNER = re.compile(
    r"(?:Signer #1|V[12] Signer:|V3\.0 Signer:"
    r"(?: \(minSdkVersion=[0-9]+, maxSdkVersion=[0-9]+\))?)"
)
STAMP_SIGNERS = {"Source Stamp Signer", "Source Stamp Signer:"}


def verify_report(report, expected):
    if not HEX_SHA256.fullmatch(expected):
        raise ValueError("invalid pinned certificate SHA-256")
    expected = expected.lower()
    lines = [line.strip() for line in report.splitlines()]
    if lines.count("Verifies") != 1 or "DOES NOT VERIFY" in lines:
        raise ValueError("missing successful verbose APK verification")
    counts = [line for line in lines if line.startswith("Number of signers:")]
    if counts != ["Number of signers: 1"]:
        raise ValueError("expected exactly one APK signer")
    if any(re.fullmatch(r"Verified using v3\.[12] scheme .*: true", line)
           for line in lines):
        raise ValueError("rotated or hybrid signer not permitted")

    identities = []
    digests = []
    for line in lines:
        # Examine every certificate identity/digest line, rather than searching
        # only for a matching fingerprint and overlooking a different signer.
        if "certificate DN" in line:
            label, sep, dn = line.partition(" certificate DN: ")
            if not sep or not dn:
                raise ValueError("malformed certificate identity")
            if label in STAMP_SIGNERS:
                continue
            if not APP_SIGNER.fullmatch(label):
                raise ValueError("unexpected app signer identity label")
            identities.append(label)
        elif "certificate SHA-256 digest" in line:
            label, sep, digest = line.partition(" certificate SHA-256 digest: ")
            if not sep or not HEX_SHA256.fullmatch(digest):
                raise ValueError("malformed certificate SHA-256 digest")
            if label in STAMP_SIGNERS:
                continue  # The source stamp is not the APK signing certificate.
            if not APP_SIGNER.fullmatch(label):
                raise ValueError("unexpected app signer digest label")
            digests.append((label, digest.lower()))

    if len(identities) != 1 or len(digests) != 1 or identities[0] != digests[0][0]:
        raise ValueError("expected exactly one matching app signer identity and digest")
    label, actual = digests[0]
    if actual != expected:
        # Certificate digests are public, unlike signing credentials.
        raise ValueError(f"APK signer certificate mismatch (expected {expected}, got {actual})")
    return label, actual


def main():
    if len(sys.argv) != 2:
        print("usage: verify-apk-signer.py <pinned-sha256> < verbose-apksigner-report",
              file=sys.stderr)
        return 2
    try:
        label, digest = verify_report(sys.stdin.read(), sys.argv[1])
    except ValueError as error:
        print(f"Signer verification failed: {error}", file=sys.stderr)
        return 1
    print(f"Verified public APK signer ({label}): {digest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
