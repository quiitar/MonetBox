#!/usr/bin/env bash
# Backward-compatible beta-only entry point.
set -euo pipefail
[ "${RUN_MODE:-}" = beta-release ] || { echo 'beta-release mode required' >&2; exit 1; }
exec bash "$(dirname -- "${BASH_SOURCE[0]}")/validate-github-release.sh" "$@"
