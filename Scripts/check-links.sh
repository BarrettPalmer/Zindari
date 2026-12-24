#!/bin/bash
# Fails when a Markdown document links to a file that does not exist, or when a published document links to one that
# .gitignore keeps local, because that link would be broken for everyone else.
set -uo pipefail
cd "$(dirname "$0")/.."
failures=0
for file in *.md docs/*/*.md; do
  while IFS= read -r target; do
    path="$(dirname "$file")/$target"
    if [ ! -e "$path" ] || { ! git check-ignore --quiet --no-index "$file" && git check-ignore --quiet --no-index "$path"; }; then
      echo "error: $file links to $target, which is missing or not published" >&2
      failures=$((failures + 1))
    fi
  done < <(grep -oE '\]\([^)#]+\)' "$file" | sed -E 's/^\]\(//; s/\)$//' | grep -vE '^https?:')
done
[ "$failures" -eq 0 ] && echo "Link checks passed."
exit "$((failures > 0))"
