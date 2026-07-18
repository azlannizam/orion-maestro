#!/usr/bin/env bash
#
# install.sh — install the Orion–Maestro skill into a target repository.
#
# Installs (copy by default) the reusable skill into:
#     <target-repo>/.claude/skills/orion-maestro/
#
# Guarantees:
#   - Refuses to touch a target that is not a Git repository.
#   - Preserves any existing .claude/ configuration (only creates the skill
#     subtree; never edits sibling files).
#   - Refuses to overwrite an existing install unless --force is given.
#   - Copies for portability by default; --symlink is optional.
#
# Usage:
#   install.sh <target-repo-path> [--symlink] [--force] [--source <skill-dir>]
#
# Options:
#   --symlink            symlink the skill instead of copying (dev convenience)
#   --force              overwrite an existing orion-maestro install
#   --source <dir>       override the skill source directory
#   -h, --help           show this help
#
# Exit codes:
#   0   installed
#   2   usage error
#   3   target is not a git repository
#   4   existing install present and --force not given (collision)
#   5   skill source not found

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
DEFAULT_SOURCE="${REPO_ROOT}/skill/orion-maestro"
VERSION_FILE="${REPO_ROOT}/VERSION"

die() { printf 'install: %s\n' "$1" >&2; exit "${2:-2}"; }
info() { printf 'install: %s\n' "$1"; }

TARGET=""
SOURCE="$DEFAULT_SOURCE"
USE_SYMLINK=0
FORCE=0

while [ "$#" -gt 0 ]; do
  case "$1" in
    --symlink) USE_SYMLINK=1; shift ;;
    --force)   FORCE=1; shift ;;
    --source)  SOURCE="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,33p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*)        die "unknown option: $1" 2 ;;
    *)
      if [ -z "$TARGET" ]; then TARGET="$1"; else die "unexpected argument: $1" 2; fi
      shift ;;
  esac
done

[ -n "$TARGET" ] || die "missing target repository path" 2
[ -d "$SOURCE" ] || die "skill source not found: $SOURCE" 5
[ -f "${SOURCE}/SKILL.md" ] || die "skill source missing SKILL.md: $SOURCE" 5

# Verify target is a git repository.
if ! git -C "$TARGET" rev-parse --show-toplevel >/dev/null 2>&1; then
  die "target is not a git repository: $TARGET" 3
fi
TARGET_TOP="$(git -C "$TARGET" rev-parse --show-toplevel)"

SKILLS_DIR="${TARGET_TOP}/.claude/skills"
DEST="${SKILLS_DIR}/orion-maestro"

# Collision handling — never clobber silently.
if [ -e "$DEST" ] || [ -L "$DEST" ]; then
  if [ "$FORCE" -ne 1 ]; then
    die "existing install present at ${DEST} — rerun with --force to overwrite" 4
  fi
  info "removing existing install at ${DEST} (--force)"
  rm -rf -- "$DEST"
fi

# Preserve existing .claude/: only create the skills subtree.
mkdir -p "$SKILLS_DIR"

VERSION="unknown"
[ -f "$VERSION_FILE" ] && VERSION="$(cat "$VERSION_FILE")"

if [ "$USE_SYMLINK" -eq 1 ]; then
  SOURCE_ABS="$(cd "$SOURCE" && pwd)"
  ln -s "$SOURCE_ABS" "$DEST"
  METHOD="symlink"
  info "linked ${DEST} -> ${SOURCE_ABS}"
else
  mkdir -p "$DEST"
  # Copy contents (portable; no reliance on cp -T).
  ( cd "$SOURCE" && tar cf - . ) | ( cd "$DEST" && tar xf - )
  METHOD="copy"
  info "copied skill into ${DEST}"
fi

# Write an install manifest for verify/uninstall (only inside the skill dir for
# copy installs; skip for symlink to avoid mutating the source tree).
if [ "$METHOD" = "copy" ]; then
  {
    printf 'method=%s\n' "$METHOD"
    printf 'version=%s\n' "$VERSION"
    printf 'source=%s\n' "$SOURCE"
  } > "${DEST}/.orion-maestro-install"
fi

# Ensure the skill's shell scripts are executable.
if [ "$METHOD" = "copy" ]; then
  chmod +x "${DEST}/scripts/"*.sh 2>/dev/null || true
fi

info "done (method: ${METHOD}, version: ${VERSION})"
info "verify with: scripts/verify-install.sh \"${TARGET_TOP}\""
exit 0
