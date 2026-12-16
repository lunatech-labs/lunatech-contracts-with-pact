#!/usr/bin/env bash
# Checks everything the demo needs, and says how to fix what is missing.
set -uo pipefail
source "$(dirname "$0")/lib.sh"

ok=true
check() { # check "label" command... ; prints a tick or a cross
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then echo "  ${GREEN}ok${RESET}   $label"; else echo "  ${RED}FAIL${RESET} $label"; ok=false; fi
}

echo "${BOLD}Checking prerequisites${RESET}"
check "docker is installed"                       command -v docker
check "docker daemon is running"                  docker info
compose_v2() { [ "$(compose version --short 2>/dev/null | sed -E 's/^v?([0-9]+).*/\1/')" -ge 2 ]; }
check "docker compose v2 or newer"               compose_v2
check "java is installed"                         command -v java
check "java is version 17 or newer"               bash -c '[ "$(java -version 2>&1 | sed -nE "s/.*version \"([0-9]+).*/\1/p" | head -1)" -ge 17 ]'
check "sbt is installed"                          command -v sbt
check "git is installed"                          command -v git
check "curl is installed"                         command -v curl
if curl -fs "$PACT_BROKER_URL/diagnostic/status/heartbeat" >/dev/null 2>&1; then
  echo "  ${GREEN}ok${RESET}   Pact Broker is running at $PACT_BROKER_URL"
elif lsof -iTCP:"$BROKER_PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "  ${RED}FAIL${RESET} port $BROKER_PORT is in use: by the broker if it is still starting (retry in a moment), otherwise pick another port with BROKER_PORT"; ok=false
else
  echo "  ${DIM}--${RESET}   Pact Broker not running yet (the demo starts it)"
fi

if $ok; then
  echo "${GREEN}${BOLD}All good.${RESET}"
else
  cat <<MSG

${BOLD}How to fix${RESET}
  Docker:  install Docker Desktop, Rancher Desktop or colima (then: colima start)
  Compose: Docker Compose v2+, as the docker plugin or the standalone docker-compose
  Java:    install a JDK 17+ (e.g. via https://sdkman.io or your package manager)
  sbt:     https://www.scala-sbt.org/download/
MSG
  exit 1
fi
