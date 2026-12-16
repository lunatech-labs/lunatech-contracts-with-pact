# Shared helpers for the demo scripts. Source it, don't run it.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Where the broker is reachable from this machine. Change the port with BROKER_PORT.
export BROKER_PORT="${BROKER_PORT:-9292}"
export PACT_BROKER_URL="${PACT_BROKER_URL:-http://localhost:$BROKER_PORT}"

# Works with both `docker compose` (v2 plugin) and the standalone `docker-compose`.
if docker compose version >/dev/null 2>&1; then COMPOSE=(docker compose); else COMPOSE=(docker-compose); fi
export COMPOSE_PROGRESS=quiet # hide compose's "Container ... Creating" lines
compose() { "${COMPOSE[@]}" -f "$ROOT/docker-compose.yml" "$@"; }

# Runs the official Pact Broker CLI in a throwaway container, pointed at the local broker.
broker_cli() { compose run --rm -T pact-broker-cli "$@"; }

# Creates the demo's environments, unless they already exist.
ensure_environments() {
  local existing
  existing="$(broker_cli list-environments --output json)"
  echo "$existing" | grep -q '"name": *"test"' ||
    broker_cli create-environment --name test --display-name Test >/dev/null
  echo "$existing" | grep -q '"name": *"production"' ||
    broker_cli create-environment --name production --display-name Production --production >/dev/null
}

# Publishes one pact file. The file goes into the container on stdin rather than through a
# volume, so it works wherever the repo lives (Docker VMs such as colima only share $HOME).
broker_publish() { # broker_publish FILE VERSION BRANCH
  local output
  if output="$(compose run --rm -T --entrypoint sh pact-broker-cli -c \
    'mkdir /tmp/pacts && cat > /tmp/pacts/pact.json && exec pact-broker-cli publish /tmp/pacts --consumer-app-version "$0" --branch "$1"' \
    "$2" "$3" < "$1" 2>&1)"; then
    echo "$output"
  elif echo "$output" | grep -q "Cannot change the content"; then
    echo "${RED}${BOLD}Version $2 was already published with a different contract.${RESET}" >&2
    echo "A version's contract can't change. Run 'make demo' to replay the story, or publish under a new VERSION." >&2
    return 1
  else
    echo "$output" >&2
    return 1
  fi
}

if [ -t 1 ]; then
  BOLD=$'\e[1m'; DIM=$'\e[2m'; RED=$'\e[31m'; GREEN=$'\e[32m'; YELLOW=$'\e[33m'; BLUE=$'\e[34m'; RESET=$'\e[0m'
else
  BOLD=""; DIM=""; RED=""; GREEN=""; YELLOW=""; BLUE=""; RESET=""
fi
