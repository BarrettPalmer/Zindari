# Sourced by the other scripts. Selects the swift.org toolchain pinned in .swift-version.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWIFT_VERSION="$(cat "$ROOT/.swift-version")"
WASM_SDK="swift-${SWIFT_VERSION}-RELEASE_wasm"

if [ "$(uname)" = Darwin ]; then
  for directory in "$HOME/Library/Developer/Toolchains" /Library/Developer/Toolchains; do
    plist="$directory/swift-${SWIFT_VERSION}-RELEASE.xctoolchain/Info.plist"
    if [ -f "$plist" ]; then
      TOOLCHAINS="$(plutil -extract CFBundleIdentifier raw "$plist")"
      export TOOLCHAINS
      break
    fi
  done
fi

if ! swift --version 2>/dev/null | grep -q "swift-${SWIFT_VERSION}-RELEASE"; then
  echo "error: swift.org toolchain ${SWIFT_VERSION} not found; see CONTRIBUTING.md" >&2
  exit 1
fi
