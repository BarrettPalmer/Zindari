#!/bin/bash
# Copies the documents that .gitignore keeps out of Git from the main checkout into this worktree, so that agents get
# the same instructions everywhere on this computer. Never overwrites a file and never adds anything to Git.
# Usage: Scripts/copy-local-documents.sh [source folder]   (default: the main checkout of this worktree)
set -euo pipefail
cd "$(dirname "$0")/.."
source="${1:-$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")}"
source="$(cd "$source" && pwd -P)"
[ "$source" != "$(pwd -P)" ] || { echo "error: this is the main checkout; name a source folder" >&2; exit 1; }
[ -f "$source/CODING_STANDARDS.md" ] || { echo "error: $source is not a checkout of this project" >&2; exit 1; }

copied=0
while IFS= read -r -d '' file; do
  case "$file" in *.build/* | *node_modules/* | *dist/* | *test-results/*) continue ;; esac
  [ ! -e "$file" ] || continue
  mkdir -p "$(dirname "$file")"
  cp "$source/$file" "$file"
  copied=$((copied + 1))
done < <(git -C "$source" ls-files -z --others --ignored --exclude-standard -- '*.md')
echo "Copied $copied local documents from $source"
