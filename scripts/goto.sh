#!/usr/bin/env bash
# Put the service code in the state of a demo step by applying scenarios/*.patch in order.
#
#   scripts/goto.sh 3b      code as it is after step 3b
#   scripts/goto.sh start   original code
#
# Steps build on each other: 2a -> 3a -> 3b -> 4a -> 4b -> 4c.
# 2b (the breaking rename) is a dead end: it is only applied when you ask for it.
# Applied patches are remembered in .demo-state, so you can jump to any step at any time.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
cd "$ROOT"

STATE_FILE=.demo-state
TARGET="${1:?usage: goto.sh start|2a|2b|3a|3b|4a|4b|4c}"

case "$TARGET" in
  start) WANTED="" ;;
  2a) WANTED="2a" ;;
  2b) WANTED="2a 2b" ;;
  3a) WANTED="2a 3a" ;;
  3b) WANTED="2a 3a 3b" ;;
  4a) WANTED="2a 3a 3b 4a" ;;
  4b) WANTED="2a 3a 3b 4a 4b" ;;
  4c) WANTED="2a 3a 3b 4a 4b 4c" ;;
  *) echo "${RED}Unknown step '$TARGET'. Use one of: start 2a 2b 3a 3b 4a 4b 4c${RESET}" >&2; exit 2 ;;
esac

patch_for() { ls scenarios/"$1"-*.patch; }

fail() {
  cat >&2 <<MSG
${RED}${BOLD}Could not $1 $2.${RESET}
The code in storefront/ or product-catalogue/ is not what this step expects,
probably because it was edited by hand. To start clean: put those two folders back as you got
them (git restore storefront product-catalogue in a git clone, or copy them from a fresh download),
delete .demo-state, and retry.
MSG
  exit 1
}

# 1. Undo what is applied, newest first.
APPLIED=""
[ -f "$STATE_FILE" ] && APPLIED="$(tr '\n' ' ' < "$STATE_FILE")"
REVERSED=""
for id in $APPLIED; do REVERSED="$id $REVERSED"; done
for id in $REVERSED; do
  p="$(patch_for "$id")"
  git apply -R --check "$p" 2>/dev/null || fail "undo" "$p"
  git apply -R "$p"
done
rm -f "$STATE_FILE"

# 2. Apply what the target step needs, oldest first.
for id in $WANTED; do
  p="$(patch_for "$id")"
  git apply --check "$p" 2>/dev/null || fail "apply" "$p"
  git apply "$p"
  echo "$id" >> "$STATE_FILE"
done

echo "${GREEN}Code is now at step: ${TARGET}${RESET}${WANTED:+  ${DIM}(patches: ${WANTED})${RESET}}"
