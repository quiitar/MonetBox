#!/usr/bin/env bash
# Validate an explicit stable or beta GitHub release against all existing tags on stdin.
# Use the same Android version-code calculation as the APK build.
set -euo pipefail

die() { printf 'github-release: %s\n' "$*" >&2; exit 1; }

[ "$#" -eq 1 ] || die 'usage: validate-github-release.sh <new-tag> < existing-tags'
[ "${GITHUB_EVENT_NAME:-}" = workflow_dispatch ] ||
  die 'GitHub release requires an explicit workflow dispatch'
case "${RUN_MODE:-}" in
  beta-release)
    [ "${GITHUB_REF:-}" = refs/heads/beta ] || die 'beta-release requires refs/heads/beta'
    ;;
  stable-release)
    [ "${GITHUB_REF:-}" = refs/heads/main ] || die 'stable-release requires refs/heads/main'
    ;;
  *) die 'expected beta-release or stable-release mode' ;;
esac
[ -z "${TEST_PATH:-}" ] && [ -z "${TEST_NAME:-}" ] &&
  [ -z "${CORE_RUN:-}" ] ||
  die 'GitHub release requires the full test suite and pinned core (no filters/core_run)'

tag=$1
# Canonical decimal components avoid ambiguous versions and shell arithmetic
# (e.g. zero-padded 08). version-code.sh enforces the numerical bounds.
stable_pattern='^v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)$'
rc_pattern='^v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)-rc\.[1-9][0-9]?$'
release_pattern='^v(0|[1-9][0-9]{0,2})\.(0|[1-9][0-9]?)\.(0|[1-9][0-9]?)(-rc\.[1-9][0-9]?|-hotfix[1-9][0-9]?)?$'
if [ "$RUN_MODE" = beta-release ]; then
  [[ "$tag" =~ $rc_pattern ]] || die 'provide a canonical vX.Y.Z-rc.N tag'
else
  [[ "$tag" =~ $stable_pattern ]] || die 'provide a canonical stable vX.Y.Z tag'
fi
root=$(git rev-parse --show-toplevel)
version_code="$root/scripts/version-code.sh"
code=$(bash "$version_code" "$tag" universal) || die 'release tag outside version-code bounds'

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
