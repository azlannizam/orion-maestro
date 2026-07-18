#!/usr/bin/env bash
#
# mock-codex.sh — a stand-in for the Codex CLI used by the test suite.
#
# The test runner copies this to <mockbin>/codex so the review bridge invokes it
# instead of the real Codex. Behavior is driven by $MOCK_CODEX_MODE:
#
#   approve     -> writes an APPROVE verdict
#   prefix      -> APPROVE, with the phrase "APPROVE WITH FIXES" only in prose
#                  (guards against the prefix-confusion bug)
#   fixes       -> APPROVE WITH FIXES
#   reject      -> REJECT
#   missing     -> a review body with no verdict line
#   ambiguous   -> two different verdict lines
#   invalid     -> an unrecognized verdict token
#   emptyfile   -> writes an empty final message
#   fail        -> exits non-zero without a usable message
#
# It honors `-o <file>` (where the real Codex writes its final message) and
# drains stdin (the prompt), exactly like `codex exec`.

set -eo pipefail

OUT=""
prev=""
for a in "$@"; do
  [ "$prev" = "-o" ] && OUT="$a"
  prev="$a"
done

# Drain the piped prompt so the writer never gets EPIPE.
cat >/dev/null 2>&1 || true

mode="${MOCK_CODEX_MODE:-approve}"

if [ "$mode" = "fail" ]; then
  printf '{"event":"error","message":"mock failure"}\n'
  printf 'mock codex: simulated failure\n' >&2
  exit 3
fi

case "$mode" in
  approve)   msg=$'Reviewed. Scope met, tests cover it.\nORION_VERDICT: APPROVE' ;;
  prefix)    msg=$'This is clean; it is NOT an "APPROVE WITH FIXES" situation.\nORION_VERDICT: APPROVE' ;;
  fixes)     msg=$'Acceptable but two changes required first.\nORION_VERDICT: APPROVE WITH FIXES' ;;
  reject)    msg=$'Out-of-scope edits found.\nORION_VERDICT: REJECT' ;;
  missing)   msg=$'I reviewed the change and have comments, but no verdict here.' ;;
  ambiguous) msg=$'ORION_VERDICT: APPROVE\nOn reflection though:\nORION_VERDICT: REJECT' ;;
  invalid)   msg=$'ORION_VERDICT: MAYBE LATER' ;;
  emptyfile) msg='' ;;
  *)         msg=$'ORION_VERDICT: APPROVE' ;;
esac

if [ -n "$OUT" ]; then
  printf '%s\n' "$msg" > "$OUT"
fi
printf '{"event":"complete"}\n'
exit 0
