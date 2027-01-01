#!/bin/bash
# Builds the container of Examples/Orders, starts it with a database, and runs the example's browser tests against it.
# Usage: Scripts/check-container.sh [browser project ...]   (default: all three browsers)
set -euo pipefail
cd "$(dirname "$0")/.."
[ $# -gt 0 ] || set -- chrome-embedded firefox-embedded webkit-embedded
export ORDERS_PORT=4177
# The browser tests log in many times from one address.
export LOGIN_CODES_PER_HOUR=1000 LOGIN_ATTEMPTS_PER_HOUR=1000
address="http://127.0.0.1:$ORDERS_PORT/"
compose() { docker compose --project-name zindari-check --file Examples/Orders/compose.yaml "$@"; }
# The tests read login codes in the server's output.
log="$(mktemp)"
# Removes only what belongs to this project name, including its data.
trap 'compose down --volumes --timeout 10; rm -f "$log"' EXIT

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

# Without an email provider, the image alone must not start: nobody may get a server that logs codes by accident.
image="$(docker inspect --format '{{.Image}}' "$(compose ps --quiet orders)")"
if refusal="$(docker run --rm --entrypoint timeout "$image" 10 /application/OrdersServer 2>&1)" || [[ "$refusal" != *EMAIL_DELIVERY=log* ]]; then
  echo "error: the server started without a way to send email, or did not say why it cannot: $refusal" >&2
  exit 1
fi

# Ends by itself when the server stops.
compose logs --follow --no-log-prefix orders > "$log" &
projects=()
for project in "$@"; do projects+=(--project "$project"); done
(cd Tests/Browser && ORDERS_SERVER="$address" ORDERS_LOG="$log" node_modules/.bin/playwright test "${projects[@]}")

# Orders and sessions must outlive the server.
cookies="$(mktemp)"
send() { curl --fail --silent --show-error --cookie "$cookies" --cookie-jar "$cookies" --header "Sec-Fetch-Site: same-origin" "$@"; }
send_json() { send --header 'Content-Type: application/json' --data "$1" "${address}$2"; }
pending="$(send_json '{"address":"restart@example.com"}' api/login-codes)"
code=
for _ in $(seq 20); do
  code="$(compose logs --no-log-prefix orders | grep --after-context 1 'Email to restart@example.com: ' \
    | sed -n 's/^Your code is \([0-9]*\)\..*/\1/p')" && break
  sleep 0.5
done
send_json "{\"pending\":$pending,\"code\":\"$code\"}" api/session > /dev/null
send_json '{"title":"Survives"}' api/orders > /dev/null
compose restart orders
wait_until_ready
orders="$(send "${address}api/orders")"
rm "$cookies"
case "$orders" in
  *Survives*) echo "Container checks passed." ;;
  *) echo "error: the order was lost in a restart: $orders" >&2; exit 1 ;;
esac
