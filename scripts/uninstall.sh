#!/usr/bin/env bash
#
# uninstall.sh — remove the Orion–Maestro skill from a target repository.
#
# Removes ONLY:
#     <target-repo>/.claude/skills/orion-maestro/
#
# It never deletes unrelated files. Other skills, other .claude/ config, and
# all product files are left untouched. If the skills directory becomes empty
# as a result, it is removed; a non-empty .claude/skills/ is preserved.
#
# Usage:
#   uninstall.sh <target-repo-path> [--force]
#
# Options:
#   --force      remove without the interactive confirmation prompt
#   -h, --help   show this help
#
# Exit codes:
#   0   removed, or nothing to remove
#   2   usage error
#   3   target is not a git repository

set -eo pipefail

die() { printf 'uninstall: %s\n' "$1" >&2; exit "${2:-2}"; }
info() { printf 'uninstall: %s\n' "$1"; }

TARGET=""
FORCE=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --force)   FORCE=1; shift ;;
    -h|--help) sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*)        die "unknown option: $1" 2 ;;
    *)
      if [ -z "$TARGET" ]; then TARGET="$1"; else die "unexpected argument: $1" 2; fi
      shift ;;
  esac
done

[ -n "$TARGET" ] || die "missing target repository path" 2

if ! git -C "$TARGET" rev-parse --show-toplevel >/dev/null 2>&1; then
  die "target is not a git repository: $TARGET" 3
fi
TARGET_TOP="$(git -C "$TARGET" rev-parse --show-toplevel)"

SKILLS_DIR="${TARGET_TOP}/.claude/skills"
DEST="${SKILLS_DIR}/orion-maestro"

if [ ! -e "$DEST" ] && [ ! -L "$DEST" ]; then
  info "no Orion–Maestro install found at ${DEST}; nothing to do."
  exit 0
fi

if [ "$FORCE" -ne 1 ]; then
  printf 'uninstall: remove %s ? [y/N] ' "$DEST"
  read -r reply || reply=""
  case "$reply" in
    y|Y|yes|YES) : ;;
    *) info "aborted; nothing removed."; exit 0 ;;
  esac
fi

# Remove ONLY the orion-maestro entry. No trailing slash so a symlink install
# removes the link, not the source it points to.
rm -rf -- "$DEST"
info "removed ${DEST}"

# Clean up an empty skills dir; preserve it if other skills remain.
if [ -d "$SKILLS_DIR" ]; then
  if [ -z "$(ls -A "$SKILLS_DIR" 2>/dev/null)" ]; then
    rmdir "$SKILLS_DIR" 2>/dev/null && info "removed empty ${SKILLS_DIR}" || true
    # And the empty .claude/ ONLY if it is now empty (never force-remove config).
    CLAUDE_DIR="${TARGET_TOP}/.claude"
    if [ -d "$CLAUDE_DIR" ] && [ -z "$(ls -A "$CLAUDE_DIR" 2>/dev/null)" ]; then
      rmdir "$CLAUDE_DIR" 2>/dev/null && info "removed empty ${CLAUDE_DIR}" || true
    fi
  else
    info "other skills remain; preserving ${SKILLS_DIR}"
  fi
fi

exit 0
