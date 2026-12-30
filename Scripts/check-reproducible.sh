#!/bin/bash
# Builds the example for both SDK variants twice: here, and from scratch in another directory. The files must be
# byte-identical. Leaves the first build in Examples/Tasks/dist for the browser tests.
set -euo pipefail
source "$(dirname "$0")/toolchain.sh"
cd "$ROOT"
workspace="$(mktemp -d "${TMPDIR:-/tmp}/zindari-reproducible.XXXXXX")"
trap 'rm -rf "$workspace"' EXIT
git ls-files --cached --others --exclude-standard -z | rsync -a --files-from=- --from0 ./ "$workspace/"

pids=""
for variant in embedded full; do
  for directory in "$ROOT" "$workspace"; do
    log="$workspace/$variant-$([ "$directory" = "$ROOT" ] && echo here || echo copy).log"
    ("$directory/Scripts/build-web.sh" "$directory/Examples/Tasks" Tasks "$variant" > "$log" 2>&1 \
      || { tail -30 "$log" >&2; exit 1; }) &
    pids="$pids $!"
  done
done
status=0
for pid in $pids; do wait "$pid" || status=1; done
[ "$status" -eq 0 ] || { echo "error: a web build failed" >&2; exit 1; }

for variant in embedded full; do
  tail -1 "$workspace/$variant-here.log"
  dist="Examples/Tasks/dist/Tasks-$variant"
  for file in app.wasm $(cd "$dist" && ls ./*.gz); do
    cmp "$dist/$file" "$workspace/$dist/$file" \
      || { echo "error: the $variant build is not reproducible: $file" >&2; exit 1; }
  done
done
echo "Reproducibility checks passed."
