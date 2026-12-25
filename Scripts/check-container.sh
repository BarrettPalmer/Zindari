#!/bin/bash
# Builds the container of Examples/Orders, starts it with a database, and runs the example's browser tests against it.
# Usage: Scripts/check-container.sh [browser project ...]   (default: all three browsers)
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || set -- chrome-embedded firefox-embedded webkit-embedded
export ORDERS_PORT=4177
address="http://127.0.0.1:$ORDERS_PORT/"
compose() { docker compose --project-name zindari-check --file Examples/Orders/compose.yaml "$@"; }
# Removes only what belongs to this project name, including its data.
trap 'compose down --volumes --timeout 10' EXIT

wait_until_ready() {
  for _ in $(seq 60); do
    if curl --fail --silent --output /dev/null "$address"; then return; fi
    sleep 0.5
  done
  compose logs orders >&2
  echo "error: the server did not start" >&2
  exit 1
}

compose up --build --detach
wait_until_ready
user="$(docker inspect --format '{{.Config.User}}' "$(compose ps --quiet orders)")"
[ "$user" = 10001:10001 ] || { echo "error: the server runs as '$user'" >&2; exit 1; }

projects=()
for project in "$@"; do projects+=(--project "$project"); done
(cd Tests/Browser && ORDERS_SERVER="$address" node_modules/.bin/playwright test "${projects[@]}")

# Orders and sessions must outlive the server.
cookies="$(mktemp)"
send() { curl --fail --silent --show-error --cookie "$cookies" --cookie-jar "$cookies" --header "Sec-Fetch-Site: same-origin" "$@"; }
send --header 'Content-Type: application/json' --data '{"name":"Restart"}' "${address}api/session" > /dev/null
send --header 'Content-Type: application/json' --data '{"title":"Survives"}' "${address}api/orders" > /dev/null
compose restart orders
wait_until_ready
orders="$(send "${address}api/orders")"
rm "$cookies"
case "$orders" in
  *Survives*) echo "Container checks passed." ;;
  *) echo "error: the order was lost in a restart: $orders" >&2; exit 1 ;;
esac
