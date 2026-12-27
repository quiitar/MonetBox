#!/usr/bin/env bash
# Validate an explicit beta RC against every existing release tag on stdin.
# Use the same Android version-code calculation as the APK build.
set -euo pipefail

die() { printf 'beta-release: %s\n' "$*" >&2; exit 1; }

[ "$#" -eq 1 ] || die 'usage: validate-beta-release.sh vX.Y.Z-rc.N < existing-tags'
[ "${GITHUB_EVENT_NAME:-}" = workflow_dispatch ] &&
  [ "${RUN_MODE:-}" = beta-release ] &&
  [ "${GITHUB_REF:-}" = refs/heads/beta ] ||
  die 'beta-release requires an explicit workflow dispatch on refs/heads/beta'
[ -z "${TEST_PATH:-}" ] && [ -z "${TEST_NAME:-}" ] &&
  [ -z "${CORE_RUN:-}" ] ||
  die 'beta-release requires the full test suite and pinned core (no filters/core_run)'

tag=$1
# Canonical decimal components avoid ambiguous versions and shell arithmetic
# (e.g. zero-padded 08). version-code.sh enforces the numerical bounds.
rc_pattern='^v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)-rc\.[1-9][0-9]?$'
release_pattern='^v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)(-rc\.[1-9][0-9]?|-hotfix[1-9][0-9]?)?$'
[[ "$tag" =~ $rc_pattern ]] || die 'provide a canonical vX.Y.Z-rc.N tag'
root=$(git rev-parse --show-toplevel)
version_code="$root/scripts/version-code.sh"
code=$(bash "$version_code" "$tag" universal) || die 'RC outside version-code bounds'

while IFS= read -r existing || [ -n "$existing" ]; do
  [ "$existing" != "$tag" ] || die "tag or release already exists: $tag"
  [[ "$existing" =~ $release_pattern ]] || continue
  previous=$(bash "$version_code" "$existing" universal 2>/dev/null) || continue
  # The PRE step is 10, larger than every ABI variant delta (0..4).
  # A greater universal code therefore upgrades all previous ABI variants.
  [ "$code" -gt "$previous" ] ||
    die "$tag is not newer than existing $existing (Android versionCode)"
done

printf '%s\n' "$code"
