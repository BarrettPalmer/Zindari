#!/bin/bash
# Usage: Scripts/build-web.sh <package-directory> <executable> [embedded|full] [--names]
# --names keeps function names, so that crash stack traces are readable. The file becomes larger.
# Writes a static site to <package-directory>/dist/<executable>-<variant>.
set -euo pipefail
source "$(dirname "$0")/toolchain.sh"

package="$1"
product="$2"
variant="${3:-embedded}"
strip=--strip-all
[ "${4:-}" != --names ] || strip=--strip-debug
case "$variant" in
  embedded) sdk="${WASM_SDK}-embedded" ;;
  full) sdk="$WASM_SDK" ;;
  *) echo "error: unknown variant '$variant'" >&2; exit 64 ;;
esac

# A reactor module stays callable after start-up, which event handlers rely on.
arguments=(
  --package-path "$package" --product "$product" --swift-sdk "$sdk" -c release
  --scratch-path "$package/.build/web-$variant"
  -Xswiftc -Osize
  # Leaves a hash of temporary compiler state out of the output, which makes builds reproducible. It only disables
  # the reuse of unchanged object files, not any optimization.
  -Xswiftc -Xfrontend -Xswiftc -disable-incremental-llvm-codegen
  -Xswiftc -Xclang-linker -Xswiftc -mexec-model=reactor
  -Xlinker --export=__main_argc_argv -Xlinker "$strip"
)
if [ "$variant" = embedded ]; then
  # Embedded Swift ships its string normalization tables separately.
  arguments+=(-Xlinker -lswiftUnicodeDataTables)
fi
swift build "${arguments[@]}"

# Everything in a web build is public. A manifest that connects browser code with server code must not go unnoticed. SwiftPM
# leaves this list for each module it compiles. Without it, the next build writes it again only if the module is still used.
server="$(find "$package/.build/web-$variant" -name ZindariServer.SwiftFileList)"
if [ -n "$server" ]; then
  rm "$server"
  echo "error: this web build contains ZindariServer; browser targets must not depend on server targets" >&2
  exit 1
fi

output="$package/dist/$product-$variant"
mkdir -p "$output"
cp "$ROOT"/Runtime/* "$output/"
cp "$(swift build "${arguments[@]}" --show-bin-path)/$product.wasm" "$output/app.wasm"
echo "$output: app.wasm $(wc -c < "$output/app.wasm" | tr -d ' ') bytes, $(gzip -9c "$output/app.wasm" | wc -c | tr -d ' ') gzipped"
