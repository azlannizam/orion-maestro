#!/usr/bin/env bash
#
# verify-install.sh — verify the Orion–Maestro skill is correctly installed.
#
# Usage:
#   verify-install.sh <target-repo-path>
#
# Exit codes:
#   0   install verified
#   1   install present but incomplete / broken
#   2   usage error
#   3   target is not a git repository
#   4   skill not installed

set -eo pipefail

die() { printf 'verify: %s\n' "$1" >&2; exit "${2:-2}"; }
pass() { printf '  [ok]   %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1"; FAILED=1; }

TARGET="${1:-}"
[ -n "$TARGET" ] || die "missing target repository path" 2

if ! git -C "$TARGET" rev-parse --show-toplevel >/dev/null 2>&1; then
  die "target is not a git repository: $TARGET" 3
fi
TARGET_TOP="$(git -C "$TARGET" rev-parse --show-toplevel)"

DEST="${TARGET_TOP}/.claude/skills/orion-maestro"

if [ ! -e "$DEST" ] && [ ! -L "$DEST" ]; then
  die "skill not installed at ${DEST}" 4
fi

printf 'verify: checking %s\n' "$DEST"
FAILED=0

# Resolve through symlink if needed.
[ -f "${DEST}/SKILL.md" ] && pass "SKILL.md present" || fail "SKILL.md missing"

for f in scripts/run-codex-review.sh scripts/parse-codex-verdict.sh; do
  if [ -f "${DEST}/${f}" ]; then
    pass "${f} present"
    [ -x "${DEST}/${f}" ] && pass "${f} executable" || fail "${f} not executable"
    # Syntax check.
    if bash -n "${DEST}/${f}" 2>/dev/null; then
      pass "${f} passes syntax check"
    else
      fail "${f} has a syntax error"
    fi
  else
    fail "${f} missing"
  fi
done

for t in templates/work-order.md templates/review-order.md templates/completion-report.md; do
  [ -f "${DEST}/${t}" ] && pass "${t} present" || fail "${t} missing"
done

if [ -f "${DEST}/.orion-maestro-install" ]; then
  # shellcheck disable=SC1090
  ver="$(grep '^version=' "${DEST}/.orion-maestro-install" | cut -d= -f2- || true)"
  method="$(grep '^method=' "${DEST}/.orion-maestro-install" | cut -d= -f2- || true)"
  pass "install manifest present (method=${method:-?}, version=${ver:-?})"
else
  # Symlink installs intentionally have no manifest; note but don't fail.
  if [ -L "$DEST" ]; then
    pass "symlink install (no manifest expected)"
  else
    fail "install manifest missing"
  fi
fi

if [ "$FAILED" -ne 0 ]; then
  printf 'verify: FAILED — install is incomplete.\n' >&2
  exit 1
fi
printf 'verify: OK — Orion–Maestro skill verified.\n'
exit 0
