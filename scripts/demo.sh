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
  $FAST || echo "${GREEN}  -> ${expected}ed, as expected${RESET}"
}

# ─────────────────────────────────────────────────────────────────────────────
act "Act 0 · A clean start"
say "An empty broker, with two environments: test and production. The code is at its starting point."
step pass make reset
look "an empty broker. Nothing has been published yet."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 1 · The happy path: contract, verify, deploy"
say "The storefront (consumer) team writes a pact test. It drives their REAL HTTP client against a Pact mock server. The by-product is a contract listing only what the storefront uses: storefront/target/pacts/storefront-product-catalogue.json"
step pass make consumer-publish VERSION=1.0.0
look "one pact, storefront -> product-catalogue. 'Last verified' is empty. Click the document icon: the pact reads as API documentation."
prompt continue

say "The product-catalogue (provider) team runs verification: the broker hands over the pacts, each recorded request is replayed against the REAL catalogue, and the result is published back."
step pass make provider-verify VERSION=2.0.0
look "the row is green. The matrix (grid icon) shows storefront 1.0.0 x product-catalogue 2.0.0: verified."
say "[PENDING] marks a contract no catalogue on main has passed before; more on that in Act 3a. The broker now knows the pair works together. It does not know yet that either runs anywhere: only deploys record that."
prompt continue

say "Before each deploy, the pipeline asks the broker: 'can I deploy?', then records the deployment. First the storefront tries test. No catalogue is recorded there, so there is nothing to check it against: it would call nothing."
step fail make deploy APP=storefront VERSION=1.0.0 ENV=test
say "The gate checks against what really runs in the target environment. So the catalogue goes first. Its gate checks the storefronts running in test: none, so nothing can break, and the answer is yes..."
step pass make deploy APP=product-catalogue VERSION=2.0.0 ENV=test
step pass make deploy APP=storefront VERSION=1.0.0 ENV=test
say "...and both are promoted to production through the same gate."
step pass make deploy APP=product-catalogue VERSION=2.0.0 ENV=production
step pass make deploy APP=storefront VERSION=1.0.0 ENV=production
look "the matrix now shows env:test and env:production badges on both versions."
running "storefront 1.0.0 and product-catalogue 2.0.0, in test and production."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 2a · The provider adds a field: safe"
say "The catalogue adds a 'description' to every product. No consumer reads it yet, and the pact only covers what the storefront actually uses. So this is a safe change, and Pact knows it."
step pass make goto STEP=2a
step pass make provider-verify VERSION=2.1.0
step pass make deploy APP=product-catalogue VERSION=2.1.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.1.0 ENV=production
look "product-catalogue 2.1.0 is green and in production. No meeting, no shared test environment, no waiting for the storefront team."
say "Pact ignores extra fields in a response, and so does the storefront's JSON decoder. This time the gate had a real check: 2.1.0 against the storefront running in each environment."
running "storefront 1.0.0 and product-catalogue 2.1.0, in test and production."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 2b · The provider renames a field: blocked"
say "A tidy-up: the catalogue renames 'name' to 'title'. It compiles, and in a real project the catalogue's own unit tests would likely pass too. But the storefront in production still reads 'name'."
step pass make goto STEP=2b
say "Verification fails, points at the exact field the storefront needs, and fails the catalogue's build: this contract passed before, so breaking it counts. The failure is published to the broker."
step fail make provider-verify VERSION=2.2.0
say "In a pipeline the red build stops here, ideally on the pull request. We try to deploy anyway, to show the gate holds too."
step fail make deploy APP=product-catalogue VERSION=2.2.0 ENV=production
look "a red row for 2.2.0, which never got an environment badge. Production still runs 2.1.0: no outage, no rollback, no incident."
say "There is no test to 'fix' on the catalogue side: the contract belongs to the storefront. The rename is not wrong, the order is. We undo it and do it properly in Act 4."
step pass make goto STEP=2a
running "unchanged: storefront 1.0.0 and product-catalogue 2.1.0."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 3a · The consumer needs something new, and ships first: blocked"
say "The storefront wants to show product images, so it now expects an 'imageUrl'. The pact test and the client change together; the test is green because it runs against the mock."
step pass make goto STEP=3a
step pass make consumer-publish VERSION=1.1.0
say "Only the catalogue's build can check a contract, and its code did not change. So in a real setup the broker fires a webhook when a contract changes, starting the catalogue's verification for its main branch and its deployed versions. Here we run it by hand, as the deployed version (2.1.0)."
step pass make provider-verify VERSION=2.1.0
say "The old contract (1.0.0, deployed) passes. The new one is PENDING and FAILED: no catalogue on main has ever passed it, so it does not break the catalogue's build (sbt reports it as 'skipped'). Two outcomes: catalogue build green, result in the broker red. So the storefront is blocked, the catalogue is not."
step fail make deploy APP=storefront VERSION=1.1.0 ENV=test
look "storefront 1.1.0 x product-catalogue 2.1.0 is red. The storefront cannot ship a feature the catalogue does not support yet."
running "unchanged. storefront 1.1.0 waits."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 3b · The provider delivers, then the consumer ships"
say "The catalogue team sees the new expectation in the broker and adds 'imageUrl'. Consumer-driven: the consumer's needs drive the provider's backlog."
step pass make goto STEP=3b
step pass make provider-verify VERSION=2.3.0
say "Provider first, then consumer, in every environment. The catalogue's deploys are checked against storefront 1.0.0, which ignores the new field. The storefront rebuilds nothing: same version, it just asks the gate again."
step pass make deploy APP=product-catalogue VERSION=2.3.0 ENV=test
step pass make deploy APP=storefront VERSION=1.1.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.3.0 ENV=production
step pass make deploy APP=storefront VERSION=1.1.0 ENV=production
look "storefront 1.1.0 x product-catalogue 2.3.0: green, and both in production."
running "storefront 1.1.0 and product-catalogue 2.3.0, in test and production."
prompt continue

# ─────────────────────────────────────────────────────────────────────────────
act "Act 4 · The rename done properly: expand, migrate, contract"
say "Same rename as Act 2b ('name' -> 'title'), in three small releases. Each one passes the gate."

say "4a EXPAND. The catalogue sends both 'title' and the old 'name'. Storefront 1.1.0 still gets 'name'; 'title' is an extra field it ignores."
step pass make goto STEP=4a
step pass make provider-verify VERSION=2.4.0
step pass make deploy APP=product-catalogue VERSION=2.4.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.4.0 ENV=production
prompt continue

say "4b MIGRATE. The storefront switches to 'title'. The webhook, by hand: the catalogue verifies the new pact as its deployed version (2.4.0), which passes straight away. Then the storefront goes to test."
step pass make goto STEP=4b
step pass make consumer-publish VERSION=1.2.0
step pass make provider-verify VERSION=2.4.0
step pass make deploy APP=storefront VERSION=1.2.0 ENV=test
running "product-catalogue 2.4.0 everywhere; storefront 1.2.0 in test, storefront 1.1.0 (reads 'name') in production."
prompt continue

say "4c CONTRACT, too eagerly. The catalogue stops sending 'name' while storefront 1.1.0 still reads it in production. Verification checks every DEPLOYED consumer version, so it fails."
step pass make goto STEP=4c
step fail make provider-verify VERSION=2.5.0
say "Test would say yes (only storefront 1.2.0 runs there). Production says no:"
step fail make deploy APP=product-catalogue VERSION=2.5.0 ENV=production
say "Blocked, and for a good reason: storefront 1.1.0 is still deployed to production and still reads 'name'. The storefront finishes its migration: 1.2.0 goes to production."
step pass make deploy APP=storefront VERSION=1.2.0 ENV=production
say "Nobody deployed reads 'name' anymore. The catalogue re-runs verification, and now it passes."
step pass make provider-verify VERSION=2.5.0
step pass make deploy APP=product-catalogue VERSION=2.5.0 ENV=test
step pass make deploy APP=product-catalogue VERSION=2.5.0 ENV=production
look "storefront 1.2.0 x product-catalogue 2.5.0, green, both in production. The breaking change shipped without ever breaking anything."
running "storefront 1.2.0 and product-catalogue 2.5.0, in test and production."

act "Done"
say "Every change went to production through the same gate, without a shared integration environment and without coordinating release dates."
say "Run 'make demo' again to start over (it resets everything first). 'make down' stops the broker."
