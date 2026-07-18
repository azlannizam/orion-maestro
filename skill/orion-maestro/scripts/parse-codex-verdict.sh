#!/usr/bin/env bash
#
# parse-codex-verdict.sh — extract exactly one Orion–Maestro review verdict.
#
# SECURITY CONTRACT (read before editing):
#   - The input is UNTRUSTED review DATA produced by an external reviewer.
#     This script parses it. It NEVER executes, sources, or evaluates it.
#   - A missing, empty, malformed, or ambiguous verdict is NEVER treated as
#     APPROVE. When in doubt, this parser fails closed (non-zero, non-approve).
#
# The parser looks ONLY for dedicated marker lines of the form:
#
#     ORION_VERDICT: <token>
#
# where <token> is exactly one of:
#     APPROVE
#     APPROVE WITH FIXES
#     REJECT
#
# Any extra prose on the marker line makes that line an INVALID token (safe).
# Because the full remainder of the line is compared for equality, "APPROVE"
# is never confused with the longer "APPROVE WITH FIXES".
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
#   missing verdict      -> exit 30
#   ambiguous verdict    -> exit 31   (more than one distinct valid verdict)
#   invalid verdict      -> exit 32   (marker present, token unrecognized)
#   usage / no input     -> exit 2
#
# Written to run on bash 3.2 (macOS default): no mapfile, no associative
# arrays, no `set -u` array-expansion pitfalls.

set -eo pipefail

MARKER="ORION_VERDICT"

die() { printf 'parse-codex-verdict: %s\n' "$1" >&2; exit "${2:-2}"; }

if [ "$#" -lt 1 ]; then
  die "no input source given (pass a file path or '-')" 2
fi

src="$1"
if [ "$src" = "-" ]; then
  content="$(cat)"
elif [ -f "$src" ]; then
  content="$(cat -- "$src")"
else
  die "input file not found: $src" 2
fi

# Marker lines: allow leading markdown/quote noise (spaces, >, *, #, _, `, -)
# before the marker, then optional spaces, then a colon. Case-insensitive on
# the marker itself; the token is validated after normalization.
marker_re='^[[:space:]>*#_`-]*'"${MARKER}"'[[:space:]]*:'

raw="$(printf '%s\n' "$content" | grep -iE "$marker_re" || true)"

if [ -z "$raw" ]; then
  die "no ${MARKER} line found in review output (treated as NON-APPROVAL)" 30
fi

# Normalize a single marker line to a canonical, uppercase token candidate.
normalize() {
  line="$1"
  # Keep only the part after the FIRST colon.
  val="${line#*:}"
  # Strip markdown emphasis / backticks / quotes.
  val="$(printf '%s' "$val" | sed -E 's/[`*_"'"'"']//g')"
  # Trim leading/trailing whitespace.
  val="$(printf '%s' "$val" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
  # Drop a single trailing period, if present.
  val="${val%.}"
  # Collapse internal whitespace runs to a single space.
  val="$(printf '%s' "$val" | tr -s '[:space:]' ' ')"
  # Trim again (period removal may have exposed trailing space).
  val="$(printf '%s' "$val" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
  # Uppercase.
  printf '%s' "$val" | tr '[:lower:]' '[:upper:]'
}

# Collect valid verdicts (newline-separated). Arrays avoided for bash 3.2.
found=""
while IFS= read -r line; do
  [ -n "$line" ] || continue
  v="$(normalize "$line")"
  case "$v" in
    "APPROVE"|"APPROVE WITH FIXES"|"REJECT")
      found="${found}${v}
"
      ;;
    *)
      : # unrecognized token on a marker line — ignored here, caught below
      ;;
  esac
done <<EOF
$raw
EOF

if [ -z "$found" ]; then
  die "found ${MARKER} line(s) but no valid token (expected: APPROVE | APPROVE WITH FIXES | REJECT)" 32
fi

distinct="$(printf '%s' "$found" | sort -u | grep -c .)"
if [ "$distinct" -ne 1 ]; then
  offenders="$(printf '%s' "$found" | sort -u | grep . | paste -sd '|' -)"
  die "ambiguous review output: multiple distinct verdicts found: ${offenders}" 31
fi

verdict="$(printf '%s' "$found" | sort -u | grep . | head -n 1)"
printf '%s\n' "$verdict"

case "$verdict" in
  "APPROVE")            exit 0  ;;
  "APPROVE WITH FIXES") exit 10 ;;
  "REJECT")             exit 20 ;;
  *)                    die "internal: unhandled verdict '$verdict'" 32 ;;
esac
