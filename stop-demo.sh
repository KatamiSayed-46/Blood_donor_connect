#!/usr/bin/env bash
# Stops the database and API containers. Data is kept for next time.
cd "$(dirname "$0")"
if docker info >/dev/null 2>&1; then DOCKER="docker"; else DOCKER="sudo docker"; fi
if $DOCKER compose version >/dev/null 2>&1; then
  $DOCKER compose down
else
  ${DOCKER%docker}docker-compose down
fi
