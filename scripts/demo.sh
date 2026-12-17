#!/usr/bin/env bash
# The full demo, step by step. Same story as docs/walkthrough.md.
#
#   scripts/demo.sh            guided: explains each step, waits for Enter, runs it
#   scripts/demo.sh --auto     no pauses; exits non-zero if any step passes or fails unexpectedly
#   scripts/demo.sh --verbose  show all output (by default only the lines that tell the story)
#   scripts/demo.sh --from 2b  run the earlier acts quickly and silently, then start guiding at Act 2b
#
# The complete output of every step always goes to .demo.log.
set -uo pipefail
source "$(dirname "$0")/lib.sh"
cd "$ROOT"

AUTO=false
VERBOSE=false
FROM=""
while [ $# -gt 0 ]; do
  case "$1" in
    --auto) AUTO=true ;;
    --verbose) VERBOSE=true ;;
    --from) FROM="${2:-}"; shift ;;
    *) echo "usage: demo.sh [--auto] [--verbose] [--from 0|1|2a|2b|3a|3b|4]" >&2; exit 2 ;;
  esac
  shift
done
case "$FROM" in
  ""|0|1|2a|2b|3a|3b|4) ;;
  *) echo "${RED}Unknown act '$FROM'. Use one of: 0 1 2a 2b 3a 3b 4${RESET}" >&2; exit 2 ;;
esac
# Fast-forwarding: run the steps before the chosen act without explanations or pauses.
FAST=false; [ -n "$FROM" ] && [ "$FROM" != 0 ] && FAST=true

LOG="$ROOT/.demo.log"
: > "$LOG"
# Keep the log readable as plain text: strip terminal colours when the demo ends.
trap 'command -v perl >/dev/null && perl -pi -e "s/\e\[[0-9;]*m//g" "$LOG"' EXIT

act() {
  if $FAST; then
    case "$1" in
      "Act $FROM "*) FAST=false; echo "${GREEN}Fast-forwarded to Act $FROM.${RESET}" ;;
      *) echo "${DIM}Fast-forwarding through: $1${RESET}"; return ;;
    esac
  fi
  echo
  echo "${BLUE}${BOLD}══════════════════════════════════════════════════════════════════════${RESET}"
  echo "${BLUE}${BOLD}  $1${RESET}"
  echo "${BLUE}${BOLD}══════════════════════════════════════════════════════════════════════${RESET}"
}

say() { $FAST && return; echo; echo "$@" | fold -s -w 100; }

look() { $FAST && return; echo "${YELLOW}  Look in the broker ($PACT_BROKER_URL): $*${RESET}"; }

# What runs where after an act: every deploy is checked against this.
running() { $FAST && return; echo; echo "${BOLD}  Now running: $*${RESET}"; }

prompt() { # prompt "run it" | prompt "continue"
  ($AUTO || $FAST) && return 0
  echo
  read -r -p "${DIM}  [Enter] to $1${RESET} " _ </dev/tty
}

# The lines worth showing an audience: what was published, what was verified and why,
# what differed, and the gate's answer. Everything else (sbt, stack traces) stays in the log.
STORY_LINES='Contract written|Created storefront version|Pact successfully|Verifying a pact between|^ *\* (latest version|consumer version)|Given product|a request for product|has status code|has a matching body|body: \$|[-+]  "|There is no verified pact|The verification for the pact|Computer says|Can .* be deployed|Deployed:|Blocked:|Code is now at step|Pact Broker is up'

highlight() {
  if $FAST; then cat > /dev/null
  elif $VERBOSE; then cat
  else grep --line-buffered -E "$STORY_LINES" || true
  fi
}

# step EXPECTED COMMAND...   EXPECTED is "pass" or "fail": what docs/walkthrough.md says will happen.
# LABEL=... step ...          says what passed or failed, when a bare "passed" would mislead.
step() {
  local expected="$1"; shift
  if ! $FAST; then
    echo
    echo "${BOLD}\$ $*${RESET}"
    prompt "run it"
    $VERBOSE || echo "${DIM}  running...${RESET}"
  fi
  echo "\$ $*" >> "$LOG"
  "$@" 2>&1 | tee -a "$LOG" | highlight
  local status=${PIPESTATUS[0]} outcome=pass
  [ "$status" -ne 0 ] && outcome=fail
  if [ "$outcome" != "$expected" ]; then
    echo "${RED}${BOLD}  -> UNEXPECTED: expected this step to ${expected}, but it ${outcome}ed. Last lines of its output:${RESET}"
    tail -n 25 "$LOG"
    echo "${RED}${BOLD}  Full output: .demo.log${RESET}"
    exit 1
  fi
  $FAST || echo "${GREEN}  -> ${LABEL:-${expected}ed}, as expected${RESET}"
}

# ─────────────────────────────────────────────────────────────────────────────
act "Act 0 · A clean start"
say "We start with an empty broker, two environments (test and production) and the original code."
step pass make reset
look "an empty broker."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 1 · The happy path: contract, verify, deploy"
say "The storefront's pact test runs its real client against a stand-in catalogue and writes down what the storefront needs: the requests it makes and the fields it reads. Once the test passes, this contract is published to the broker."
step pass make consumer-publish VERSION=1.0.0
look "one contract, storefront -> product-catalogue, not verified yet. The document icon shows it as readable API docs."
prompt continue

say "The catalogue's verification test gets the contract from the broker, sends each request to the real catalogue, and checks the answers. The result goes back to the broker."
step pass make provider-verify VERSION=2.0.0
look "the row is green: storefront 1.0.0 and product-catalogue 2.0.0 work together."
say "[PENDING] means this contract has never passed before; Act 3a shows why that matters."
prompt continue

say "Before every deploy we ask the broker 'can I deploy?', and only a yes goes ahead. The storefront tries test first."
step fail make deploy APP=storefront VERSION=1.0.0 ENV=test
say "The storefront depends on the catalogue, and there is no catalogue in test yet, so the storefront can't deploy there."
say "The catalogue doesn't depend on any other app, and there is no storefront in test it could break, so it can deploy. Catalogue first, then storefront..."
step pass make deploy APP=product-catalogue VERSION=2.0.0 ENV=test
step pass make deploy APP=storefront VERSION=1.0.0 ENV=test
say "Production: same order, same check."
step pass make deploy APP=product-catalogue VERSION=2.0.0 ENV=production
step pass make deploy APP=storefront VERSION=1.0.0 ENV=production
look "the matrix (grid icon): both versions now have test and production badges."
running "storefront 1.0.0 and product-catalogue 2.0.0, in test and production."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 2a · The provider adds a field: safe"
say "The catalogue adds a 'description' field. The storefront doesn't read it, so its contract doesn't mention it."
step pass make goto STEP=2a
step pass make provider-verify VERSION=2.1.0
step pass make deploy APP=product-catalogue VERSION=2.1.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.1.0 ENV=production
look "product-catalogue 2.1.0 is green and in production. The storefront team didn't have to do anything."
say "Extra fields are fine, because the storefront ignores them. This time the gate also had a storefront to check against, in both environments."
running "storefront 1.0.0 and product-catalogue 2.1.0, in test and production."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 2b · The provider renames a field: blocked"
say "The catalogue renames 'name' to 'title'. It compiles and its own tests would likely pass, but the storefront still reads 'name'."
step pass make goto STEP=2b
say "Verification fails, names the missing field ('name') and turns the catalogue's build red."
step fail make provider-verify VERSION=2.2.0
say "Normally the red build stops here, but we try to deploy anyway to show the gate also says no."
step fail make deploy APP=product-catalogue VERSION=2.2.0 ENV=production
look "2.2.0 is red and has no environment badge. Production still runs 2.1.0."
say "The rename itself isn't wrong, the order is, so we undo it here and do it safely in Act 4."
step pass make goto STEP=2a
running "unchanged (storefront 1.0.0, product-catalogue 2.1.0)."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 3a · The consumer needs something new, and ships first: blocked"
say "The storefront wants to show product images, so it now needs an 'imageUrl' field. Its pact test passes, because the stand-in catalogue returns whatever the contract says."
step pass make goto STEP=3a
step pass make consumer-publish VERSION=1.1.0
say "The catalogue's code didn't change, so nothing would check the new contract. In real life the broker triggers the catalogue's verification with a webhook; here we run it by hand, for the catalogue version in test and production (2.1.0)."
LABEL="catalogue build passed (the failing contract is pending)" step pass make provider-verify VERSION=2.1.0
say "The new contract fails because the catalogue has no 'imageUrl'. The catalogue's build still stays green: a contract that has never passed is 'pending' and doesn't fail the build. The failure is recorded though, so the storefront is blocked."
step fail make deploy APP=storefront VERSION=1.1.0 ENV=test
look "storefront 1.1.0 x product-catalogue 2.1.0 is red."
running "unchanged (storefront 1.1.0 waits to deploy)."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 3b · The provider delivers, then the consumer ships"
say "The catalogue team sees in the broker what the storefront needs, and adds 'imageUrl'."
step pass make goto STEP=3b
step pass make provider-verify VERSION=2.3.0
say "Catalogue first, then storefront, in each environment. The old storefront ignores the new field, and the new storefront doesn't need rebuilding: it just asks the gate again."
step pass make deploy APP=product-catalogue VERSION=2.3.0 ENV=test
step pass make deploy APP=storefront VERSION=1.1.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.3.0 ENV=production
step pass make deploy APP=storefront VERSION=1.1.0 ENV=production
look "storefront 1.1.0 x product-catalogue 2.3.0: green, and both in production."
running "storefront 1.1.0 and product-catalogue 2.3.0, in test and production."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 4 · The rename done properly: expand, migrate, contract"
say "The rename from Act 2b again ('name' -> 'title'), this time in three steps."

say "4a EXPAND: the catalogue sends both 'name' and 'title'. The storefront still reads 'name', so nothing breaks."
step pass make goto STEP=4a
step pass make provider-verify VERSION=2.4.0
step pass make deploy APP=product-catalogue VERSION=2.4.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.4.0 ENV=production
prompt continue

say "4b MIGRATE: the storefront switches to 'title'. The catalogue already sends it, so the new contract passes straight away and the storefront can go to test."
step pass make goto STEP=4b
step pass make consumer-publish VERSION=1.2.0
step pass make provider-verify VERSION=2.4.0
step pass make deploy APP=storefront VERSION=1.2.0 ENV=test
running "product-catalogue 2.4.0 everywhere; storefront 1.2.0 in test, storefront 1.1.0 (reads 'name') in production."
prompt continue

say "4c CONTRACT: the catalogue stops sending 'name', but too early: the storefront in production (1.1.0) still reads it. Verification checks every deployed storefront version, so it fails."
step pass make goto STEP=4c
step fail make provider-verify VERSION=2.5.0
say "Test would say yes: only the new storefront runs there. Production says no:"
step fail make deploy APP=product-catalogue VERSION=2.5.0 ENV=production
say "First the storefront finishes its switch: 1.2.0 goes to production."
step pass make deploy APP=storefront VERSION=1.2.0 ENV=production
say "No deployed storefront reads 'name' anymore, so verification passes now."
step pass make provider-verify VERSION=2.5.0
step pass make deploy APP=product-catalogue VERSION=2.5.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.5.0 ENV=production
look "storefront 1.2.0 x product-catalogue 2.5.0, green, both in production. The breaking change shipped without ever breaking anything."
running "storefront 1.2.0 and product-catalogue 2.5.0, in test and production."

act "Done"
say "Every change reached production through the same check: no shared test environment, no release dates to agree on."
say "Run 'make demo' again to start over (it resets everything first). 'make down' stops the broker."
