#!/bin/bash
# Simulates a fresh checkout: stages the project in a temporary repository, lets Git write the files out again, then
# checks, tests and builds there. The project's own repository is not touched.
# This proves that nothing depends on neighbouring directories, caches in the repository or ignored files.
set -euo pipefail
source "$(dirname "$0")/toolchain.sh"
cd "$ROOT"
workspace="$(mktemp -d "${TMPDIR:-/tmp}/zindari-clean.XXXXXX")"
trap 'rm -rf "$workspace"' EXIT
git ls-files --cached --others --exclude-standard -z | rsync -a --files-from=- --from0 ./ "$workspace/staged/"
git init --quiet "$workspace/staged"
git -C "$workspace/staged" add --all
git -C "$workspace/staged" checkout-index --all --prefix="$workspace/checkout/"
cd "$workspace/checkout"
git init --quiet
Scripts/check.sh --static
swift test > test.log 2>&1 & tests=$!
Scripts/build-web.sh Examples/Tasks Tasks embedded > web.log 2>&1 & web=$!
status=0
wait "$tests" || { status=1; tail -30 test.log >&2; }
wait "$web" || { status=1; tail -30 web.log >&2; }
grep 'Test run with' test.log || true
tail -1 web.log
[ "$status" -eq 0 ] && echo "Clean build passed."
exit "$status"
