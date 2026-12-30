#!/bin/bash
# The single entry point for all checks. People, Claude Code, Codex and CI run the same commands.
#   check.sh --static   format, coding standards, isolation, links (seconds)
#   check.sh            static checks, agent hooks, public API and native tests, including those of the adapters. Needs Docker or PostgreSQL
#   check.sh --web      everything above, then web builds, reproducibility and browser tests
set -euo pipefail
source "$(dirname "$0")/toolchain.sh"
cd "$ROOT"
level="${1:-}"
case "$level" in "" | --static | --web) ;; *) echo "error: unknown option $level" >&2; exit 64 ;; esac

# Every check runs even if an earlier one fails, so one pass shows all problems.
status=0
git ls-files --cached --others --exclude-standard -- '*.swift' | tr '\n' '\0' \
  | xargs -0 swift format lint --strict --parallel && echo "Format checks passed." || status=1
node Scripts/check-standards.mjs || status=1
node Scripts/test-checks.mjs || status=1
node Scripts/test-create.mjs > /dev/null && echo "Tests of new applications passed." || status=1
Scripts/check-isolation.sh || status=1
Scripts/check-links.sh || status=1
[ "$status" -eq 0 ] || exit 1
[ "$level" != --static ] || exit 0

# These do not depend on each other.
node Scripts/test-agent-hooks.mjs & hooks=$!
node Scripts/public-api.mjs & interface=$!
swift test || status=1
# After the main tests, because both compile the framework and would compete for the processor.
swift test --package-path Adapters/ZindariHummingbird || status=1
if [ "${ZINDARI_WITHOUT_DATABASE:-}" = true ]; then
  echo "NOT TESTED: ZindariPostgres and the stores of Examples/Orders, because ZINDARI_WITHOUT_DATABASE is set"
else
  Scripts/with-database.sh bash -c 'swift test --package-path Adapters/ZindariPostgres \
    && swift test --package-path Examples/Orders' || status=1
fi
wait "$hooks" || status=1
wait "$interface" || status=1
[ "$status" -eq 0 ] || exit 1

if [ "$level" = --web ]; then
  Scripts/check-reproducible.sh
  # Two at a time: the variants are independent, but each build already uses several processor cores.
  for site in "Tests/Browser/Fixture Fixture" "Examples/Orders OrdersClient"; do
    # shellcheck disable=SC2086 # The two words are two arguments.
    Scripts/build-web.sh $site embedded & embedded=$!
    # shellcheck disable=SC2086
    Scripts/build-web.sh $site full & full=$!
    wait "$embedded"
    wait "$full"
  done
  swift build --package-path Examples/Orders --product OrdersServer
  cp "$(swift build --package-path Examples/Orders --show-bin-path)/OrdersServer" Examples/Orders/dist/
  (cd Tests/Browser && node_modules/.bin/playwright test)
  node Scripts/test-create.mjs --web
fi
