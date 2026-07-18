#!/usr/bin/env bash
#
# parse-codex-verdict.sh — extract exactly one Orion–Maestro review verdict.
#
# SECURITY CONTRACT (read before editing):
#   - The input is UNTRUSTED review DATA produced by an external reviewer.
#     This script parses it. It NEVER executes, sources, or evaluates it.
#   - The parser fails CLOSED. Anything other than a single, exact, correctly
#     placed verdict is a NON-APPROVAL. In particular the following are NEVER
#     APPROVE: no marker, more than one marker, a decorated/lowercase/punctuated
#     marker, an unknown token, or a marker that is not the final content line.
#
# ACCEPTANCE CONTRACT (strict):
#   The reviewer's output must end with EXACTLY ONE line that, after removing at
#   most a single trailing CR (CRLF), is BYTE-EXACT equal to one of (no leading
#   or trailing whitespace, no embedded control characters):
#
#       ORION_VERDICT: APPROVE
#       ORION_VERDICT: APPROVE WITH FIXES
#       ORION_VERDICT: REJECT
#
#   That line must be the LAST non-blank line of the output, and no other line
#   anywhere may look like an ORION_VERDICT marker. Full-string equality means
#   "APPROVE" is never confused with the longer "APPROVE WITH FIXES".
#
# Usage:
#   parse-codex-verdict.sh <file>   # read the reviewer's final message from file
#   parse-codex-verdict.sh -        # read from stdin
#
# On success, prints the canonical verdict token to stdout and exits:
#   APPROVE              -> exit 0
#   APPROVE WITH FIXES   -> exit 10
#   REJECT               -> exit 20
#
# On failure, prints a diagnostic to stderr, prints NOTHING to stdout, exits:
#   missing verdict      -> exit 30   (no marker line at all)
#   ambiguous verdict    -> exit 31   (more than one marker line)
#   invalid verdict      -> exit 32   (marker malformed, unknown, or misplaced)
#   usage / no input     -> exit 2
#
# Written to run on bash 3.2 (macOS default): no mapfile, no associative arrays.

set -eo pipefail

MARKER="ORION_VERDICT"

die() { printf 'parse-codex-verdict: %s\n' "$1" >&2; exit "${2:-2}"; }

if [ "$#" -lt 1 ]; then
  die "no input source given (pass a file path or '-')" 2
fi

src="$1"
TMP_IN=""
cleanup_in() { [ -n "$TMP_IN" ] && rm -f "$TMP_IN" 2>/dev/null || true; }
trap cleanup_in EXIT

if [ "$src" = "-" ]; then
  TMP_IN="$(mktemp 2>/dev/null || mktemp -t orionverdict)"
  cat > "$TMP_IN"
  src="$TMP_IN"
elif [ -f "$src" ]; then
  :
else
  die "input file not found: $src" 2
fi

# Reject NUL/binary input. Bash command substitution silently DROPS NUL bytes, so
# without this an input like "ORION_VERDICT:<NUL> APPROVE" would collapse to the
# exact token and be approved. Fail closed on any NUL byte.
if [ "$(LC_ALL=C tr -cd '\000' < "$src" | wc -c | tr -d '[:space:]')" != "0" ]; then
  die "invalid: input contains NUL/binary bytes (refused)" 32
fi

content="$(cat -- "$src")"

# ---- 1. Detect ALL marker-looking lines (tolerant, case-insensitive). ------
# Leading decoration (whitespace, >, *, #, _, backtick, -) then the marker word
# then optional spaces then a colon. This tolerant detector exists to COUNT
# marker lines so we can fail closed on duplicates/decoys — not to accept them.
detect_re='^[[:space:]>*#_`-]*'"${MARKER}"'[[:space:]]*:'

marker_lines="$(printf '%s\n' "$content" | grep -niE "$detect_re" || true)"

if [ -z "$marker_lines" ]; then
  die "no ${MARKER} line found in review output (treated as NON-APPROVAL)" 30
fi

marker_count="$(printf '%s\n' "$marker_lines" | grep -c .)"
if [ "$marker_count" -ne 1 ]; then
  die "ambiguous: ${marker_count} ${MARKER} marker lines found; expected exactly one" 31
fi

# ---- 2. The single marker must be the LAST non-blank line. ------------------
marker_lineno="$(printf '%s\n' "$marker_lines" | head -n 1 | cut -d: -f1)"
last_nonblank_lineno="$(printf '%s\n' "$content" | grep -nE '[^[:space:]]' | tail -n 1 | cut -d: -f1)"

if [ "$marker_lineno" != "$last_nonblank_lineno" ]; then
  die "invalid: ${MARKER} marker is not the final content line (line ${marker_lineno} of ${last_nonblank_lineno})" 32
fi

# ---- 3. Strict, BYTE-EXACT acceptance of the marker line. -------------------
# Read the raw marker line. The ONLY normalization allowed is removing a single
# trailing CR (a CRLF line ending). We do NOT strip embedded control characters
# or surrounding whitespace: doing so would let e.g. "ORION_VERDICT:\r APPROVE"
# or "  ORION_VERDICT: APPROVE" be smuggled through as an approval. Anything but
# the exact byte sequence is a non-approval.
marker_raw="$(printf '%s\n' "$content" | sed -n "${marker_lineno}p")"
marker_raw="${marker_raw%$'\r'}"

case "$marker_raw" in
  "ORION_VERDICT: APPROVE")            printf 'APPROVE\n';            exit 0  ;;
  "ORION_VERDICT: APPROVE WITH FIXES") printf 'APPROVE WITH FIXES\n'; exit 10 ;;
  "ORION_VERDICT: REJECT")             printf 'REJECT\n';             exit 20 ;;
  *)
    die "invalid: marker line is not an exact verdict (got: '${marker_raw}')" 32
    ;;
esac
