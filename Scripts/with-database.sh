#!/bin/bash
# Runs a command with an empty PostgreSQL server, whose address is in ZINDARI_TEST_DATABASE.
# Uses the server in that variable if there is one. Otherwise it starts one with Docker and removes it afterwards.
# Usage: Scripts/with-database.sh <command> [argument ...]
set -euo pipefail
[ $# -gt 0 ] || { echo "error: no command" >&2; exit 64; }
[ -z "${ZINDARI_TEST_DATABASE:-}" ] || exec "$@"

image=postgres:18-alpine@sha256:8b91ad9fee480dd9c050dd82285299bd6922db2a7cf19afb00fdb936ec561ce5
if ! docker info > /dev/null 2>&1; then
  echo "error: this check needs PostgreSQL. Start Docker, or set ZINDARI_TEST_DATABASE" >&2
  exit 1
fi
# Only this computer can reach it, and it keeps its data in memory.
container="$(docker run --detach --rm --tmpfs /var/lib/postgresql --publish 127.0.0.1::5432 \
  --env POSTGRES_USER=zindari --env POSTGRES_PASSWORD=test "$image")"
trap 'docker rm --force --volumes "$container" > /dev/null' EXIT
# The image first starts a server for its own setup, which does not listen on the network.
ready=false
for _ in $(seq 60); do
  if docker exec "$container" pg_isready --quiet --host 127.0.0.1 --username zindari; then ready=true; break; fi
  sleep 0.5
done
[ "$ready" = true ] || { echo "error: PostgreSQL did not start" >&2; exit 1; }
port="$(docker port "$container" 5432/tcp | sed 's/.*://')"
export ZINDARI_TEST_DATABASE="postgres://zindari:test@127.0.0.1:$port/zindari?sslmode=disable"
"$@"
