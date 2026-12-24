#!/bin/bash
# Fails when research material or undeclared dependencies reach the production repository. See AGENTS.md.
set -uo pipefail
cd "$(dirname "$0")/.."
failures=0
fail() { echo "error: $1" >&2; failures=$((failures + 1)); }
project_files() { git ls-files --cached --others --exclude-standard "$@"; }
# These enforce or test the rule, so they have to name the directory.
enforcers=" Scripts/check-isolation.sh Scripts/agent-hook.mjs Scripts/test-agent-hooks.mjs "

# 1. Production files must not mention the research directory. Documentation may.
while IFS= read -r file; do
  [[ "$enforcers" == *" $file "* ]] || [ -d "$file" ] || ! grep -q 'zindari-research' "$file" || fail "$file refers to the research directory"
done < <(project_files | grep -vE '\.md$|^\.gitignore$')

# 2. No submodules or nested repositories, which includes reference clones.
[ ! -e .gitmodules ] || fail ".gitmodules exists"
git ls-files --stage | grep -q '^160000' && fail "the index contains a submodule"
while IFS= read -r nested; do fail "nested repository at $nested"; done \
  < <(find . -mindepth 2 -name .git -not -path '*/.build/*' -not -path '*/node_modules/*')

# 3. No symbolic links in the project.
while IFS= read -r file; do
  [ ! -L "$file" ] || fail "$file is a symbolic link"
done < <(project_files)

# 4. Every dependency needs a row with a license under "Selected" in DEPENDENCIES.md.
selected="$(sed -n '/^## Selected/,/^## Rejected/p' DEPENDENCIES.md)"
require_record() {
  local row
  row="$(grep -F "| $1 |" <<< "$selected" | head -1)"
  if [ -z "$row" ]; then
    fail "$2 uses $1, which DEPENDENCIES.md does not list as selected"
  elif [ -z "$(cut -d'|' -f4 <<< "$row" | tr -d ' ')" ]; then
    fail "$1 has no license in DEPENDENCIES.md"
  fi
}
while IFS= read -r manifest; do
  while IFS= read -r url; do require_record "$(basename "$url" .git)" "$manifest"; done \
    < <(grep -oE 'url: *"[^"]+"' "$manifest" | sed -E 's/.*"([^"]+)"/\1/')
  while IFS= read -r path; do
    resolved="$(cd "$(dirname "$manifest")" && cd "$path" 2>/dev/null && pwd)"
    case "$resolved/" in "$PWD"/*) ;; *) fail "$manifest depends on $path, outside the repository" ;; esac
  done < <(grep -oE '\.package\([^)]*path: *"[^"]+"' "$manifest" | sed -E 's/.*path: *"([^"]+)"/\1/')
done < <(project_files | grep -E '(^|/)Package(@swift-[0-9.]+)?\.swift$')
while IFS= read -r manifest; do
  while IFS= read -r name; do require_record "$name" "$manifest"; done \
    < <(node -p 'const p = JSON.parse(require("fs").readFileSync(process.argv[1])); Object.keys({ ...p.dependencies, ...p.devDependencies }).join("\n")' "$manifest" | grep .)
done < <(project_files | grep -E '(^|/)package\.json$')

[ "$failures" -eq 0 ] && echo "Isolation checks passed."
exit "$((failures > 0))"
