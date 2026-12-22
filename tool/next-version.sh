#!/usr/bin/env bash
# Print the next release tag, or nothing when no commit since the last tag needs a release.
set -euo pipefail

status=0
version="$(cz bump --yes --get-next)" || status=$?

case "$status" in
  0) echo "v$version" ;;
  # commitizen's NO_COMMITS_FOUND and NO_INCREMENT
  3 | 21) echo "Nothing to release." >&2 ;;
  *) exit "$status" ;;
esac
