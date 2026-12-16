#!/usr/bin/env bash
# What a deployment pipeline does, in two calls:
#   1. can-i-deploy        ask the broker whether this version is compatible with what runs in ENV
#   2. record-deployment   only if the answer was yes: tell the broker this version now runs in ENV
# (The actual "deploy" in between is imaginary: this is a demo.)
set -euo pipefail
source "$(dirname "$0")/lib.sh"

APP="${1:?usage: deploy.sh APP VERSION ENV}"
VERSION="${2:?usage: deploy.sh APP VERSION ENV}"
ENVIRONMENT="${3:?usage: deploy.sh APP VERSION ENV}"

echo "${BOLD}Can ${APP} ${VERSION} be deployed to ${ENVIRONMENT}?${RESET}"
if broker_cli can-i-deploy --pacticipant "$APP" --version "$VERSION" --to-environment "$ENVIRONMENT"; then
  broker_cli record-deployment --pacticipant "$APP" --version "$VERSION" --environment "$ENVIRONMENT" >/dev/null
  echo "${GREEN}${BOLD}Deployed: ${APP} ${VERSION} now runs in ${ENVIRONMENT} (recorded in the broker).${RESET}"
else
  echo "${RED}${BOLD}Blocked: ${APP} ${VERSION} was NOT deployed to ${ENVIRONMENT}. ${ENVIRONMENT} is unchanged.${RESET}"
  exit 1
fi
