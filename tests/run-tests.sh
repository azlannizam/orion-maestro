#!/usr/bin/env bash
#
# run-tests.sh — Orion–Maestro dry-run validation suite.
#
# Self-contained. No network, no real Codex. Uses tests/mock-codex.sh as a
# stand-in Codex CLI and throwaway git repos under a temp dir. Covers the full
# work-order validation matrix plus the security hardening:
#   fresh repo install / existing .claude / collision / missing work order /
#   external work order / option-like selector / secret abort / missing Codex /
#   Codex failure / invalid / ambiguous / non-final / decorated verdict /
#   APPROVE / APPROVE WITH FIXES / REJECT / uninstall preserves unrelated files.
#
# Runs on bash 3.2 (macOS default).

set -eo pipefail

TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "${TESTS_DIR}/.." && pwd)"

PARSER="${ROOT}/skill/orion-maestro/scripts/parse-codex-verdict.sh"
BRIDGE="${ROOT}/skill/orion-maestro/scripts/run-codex-review.sh"
INSTALL="${ROOT}/scripts/install.sh"
UNINSTALL="${ROOT}/scripts/uninstall.sh"
VERIFY="${ROOT}/scripts/verify-install.sh"

# A PATH that deliberately EXCLUDES the real codex (in /opt/homebrew/bin).
SAFE_PATH="/usr/bin:/bin"

WORK="$(mktemp -d 2>/dev/null || mktemp -d -t orion)"
MOCKBIN="${WORK}/mockbin"
mkdir -p "$MOCKBIN"
cp "${TESTS_DIR}/mock-codex.sh" "${MOCKBIN}/codex"
chmod +x "${MOCKBIN}/codex"
MOCK_PATH="${MOCKBIN}:${SAFE_PATH}"

chmod +x "$PARSER" "$BRIDGE" "$INSTALL" "$UNINSTALL" "$VERIFY" 2>/dev/null || true

cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

PASSN=0
FAILN=0
OUT_LAST=""

check() { # desc want got
  if [ "$3" -eq "$2" ]; then
    printf 'PASS  %s (exit %s)\n' "$1" "$3"; PASSN=$((PASSN+1))
  else
    printf 'FAIL  %s (want %s got %s)\n' "$1" "$2" "$3"
    [ -n "$OUT_LAST" ] && printf '      out: %s\n' "$(printf '%s' "$OUT_LAST" | tr '\n' '|' | cut -c1-240)"
    FAILN=$((FAILN+1))
  fi
}

runx() { # desc want -- cmd...
  local desc="$1" want="$2"; shift 2
  local rc
  set +e
  OUT_LAST="$("$@" 2>&1)"
  rc=$?
  set -e
  check "$desc" "$want" "$rc"
}

assert_contains() { # desc needle
  case "$OUT_LAST" in
    *"$2"*) printf 'PASS  %s (found "%s")\n' "$1" "$2"; PASSN=$((PASSN+1)) ;;
    *)      printf 'FAIL  %s (missing "%s")\n' "$1" "$2"; FAILN=$((FAILN+1)) ;;
  esac
}

git_here() { git -c user.email=t@example.com -c user.name=tester -C "$1" "${@:2}"; }

mkrepo_with_change() { # dir
  local d="$1"
  mkdir -p "$d"
  git_here "$d" init -q
  printf 'v1\n' > "$d/file.txt"
  git_here "$d" add file.txt
  git_here "$d" commit -q -m 'initial'
  printf 'v2\n' >> "$d/file.txt"
  git_here "$d" add file.txt
  git_here "$d" commit -q -m 'change under review'
}

echo "=== Orion–Maestro validation suite ==="
echo "workdir: $WORK"
echo

# ---------------------------------------------------------------------------
echo "--- verdict parser (unit, strict fail-closed) ---"
F="${WORK}/fix"; mkdir -p "$F"
printf 'Reviewed.\nORION_VERDICT: APPROVE\n'                 > "$F/approve.txt"
printf 'Notes.\nORION_VERDICT: APPROVE WITH FIXES\n'         > "$F/fixes.txt"
printf 'Notes.\nORION_VERDICT: REJECT\n'                     > "$F/reject.txt"
printf 'I forgot the verdict line entirely.\n'              > "$F/missing.txt"
printf 'ORION_VERDICT: APPROVE\nORION_VERDICT: REJECT\n'     > "$F/ambiguous.txt"
printf 'ORION_VERDICT: MAYBE LATER\n'                        > "$F/invalid.txt"
printf 'This is NOT an APPROVE WITH FIXES case.\nORION_VERDICT: APPROVE\n' > "$F/prefix.txt"
printf '> ORION_VERDICT: **REJECT**.\n'                      > "$F/decorated.txt"
printf '`ORION_VERDICT: APPROVE`\n'                          > "$F/fenced.txt"
printf 'ORION_VERDICT: APPROVE\nORION_VERDICT: APPROVE\n'    > "$F/dup.txt"
printf 'ORION_VERDICT: MAYBE\nORION_VERDICT: APPROVE\n'      > "$F/mixed.txt"
printf 'ORION_VERDICT: APPROVE\ntrailing prose after verdict\n' > "$F/nonfinal.txt"
printf 'orion_verdict: approve\n'                            > "$F/lower.txt"
printf 'ORION_VERDICT: APPROVE\r\n'                          > "$F/crlf.txt"
printf 'ORION_VERDICT:\r APPROVE\n'                          > "$F/crinject.txt"
printf '  ORION_VERDICT: APPROVE\n'                          > "$F/leadspace.txt"
printf 'ORION_VERDICT: APPROVE  \n'                          > "$F/trailspace.txt"
printf 'ORION_VERDICT:\000 APPROVE\n'                        > "$F/nul.txt"

runx "parser APPROVE"              0  env "PATH=$SAFE_PATH" bash "$PARSER" "$F/approve.txt"
assert_contains "parser APPROVE token" "APPROVE"
runx "parser APPROVE WITH FIXES"   10 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/fixes.txt"
assert_contains "parser FIXES token" "APPROVE WITH FIXES"
runx "parser REJECT"               20 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/reject.txt"
runx "parser missing -> 30"        30 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/missing.txt"
runx "parser ambiguous -> 31"      31 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/ambiguous.txt"
runx "parser invalid token -> 32"  32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/invalid.txt"
runx "parser prefix-safety APPROVE" 0 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/prefix.txt"
assert_contains "parser prefix token exactly APPROVE" "APPROVE"
runx "parser decorated -> 32 (strict)" 32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/decorated.txt"
runx "parser fenced -> 32 (strict)"    32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/fenced.txt"
runx "parser duplicate markers -> 31"  31 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/dup.txt"
runx "parser mixed valid+invalid -> 31" 31 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/mixed.txt"
runx "parser non-final marker -> 32"   32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/nonfinal.txt"
runx "parser lowercase -> 32 (strict)" 32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/lower.txt"
runx "parser CRLF normal -> 0"      0  env "PATH=$SAFE_PATH" bash "$PARSER" "$F/crlf.txt"
runx "parser embedded-CR inject -> 32" 32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/crinject.txt"
runx "parser leading space -> 32"   32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/leadspace.txt"
runx "parser trailing space -> 32"  32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/trailspace.txt"
runx "parser NUL/binary file -> 32" 32 env "PATH=$SAFE_PATH" bash "$PARSER" "$F/nul.txt"
runx "parser no-arg usage -> 2"     2  env "PATH=$SAFE_PATH" bash "$PARSER"
runx "parser missing-file -> 2"     2  env "PATH=$SAFE_PATH" bash "$PARSER" "$F/does-not-exist.txt"

# stdin mode
set +e
OUT_LAST="$(printf 'ORION_VERDICT: APPROVE\n' | env "PATH=$SAFE_PATH" bash "$PARSER" - 2>&1)"; rc=$?
set -e
check "parser stdin APPROVE" 0 "$rc"

set +e
OUT_LAST="$(printf 'ORION_VERDICT:\000 APPROVE\n' | env "PATH=$SAFE_PATH" bash "$PARSER" - 2>&1)"; rc=$?
set -e
check "parser stdin NUL -> 32" 32 "$rc"

echo
# ---------------------------------------------------------------------------
echo "--- codex review bridge (mock) ---"
REPO="${WORK}/repo"
mkrepo_with_change "$REPO"
WO="${REPO}/work-order.md"
printf '# WO\nIn scope: bump file.txt to v2.\n' > "$WO"
# Unique evidence dir per call. Must use mktemp (not a shared counter): ev() is
# invoked via $(ev) in a subshell, so a counter increment would not persist and
# every call would collide on the same directory.
mkdir -p "${WORK}/ev"
ev() { mktemp -d "${WORK}/ev/r.XXXXXX"; }

runx "bridge APPROVE -> 0"  0  env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
assert_contains "bridge prints APPROVE" "APPROVE"
runx "bridge prefix-safety -> 0" 0 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=prefix" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge APPROVE WITH FIXES -> 10" 10 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=fixes" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge REJECT -> 20" 20 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=reject" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge missing verdict -> 30" 30 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=missing" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge ambiguous -> 31" 31 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=ambiguous" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge invalid -> 32" 32 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=invalid" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge empty final msg -> 30" 30 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=emptyfile" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge codex failure -> 41" 41 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=fail" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge codex unavailable -> 40" 40 env "PATH=$SAFE_PATH" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge missing --work-order -> 2" 2 env "PATH=$MOCK_PATH" bash "$BRIDGE" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge not-a-git-repo -> 3" 3 env "PATH=$MOCK_PATH" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "${WORK}/not-a-repo" --evidence-dir "$(ev)"

# work order resolution: nonexistent path, external path, ID resolution
runx "bridge nonexistent work-order path -> 2" 2 env "PATH=$MOCK_PATH" bash "$BRIDGE" --work-order "$REPO/does-not-exist.md" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
WO_EXT="${WORK}/external-wo.md"; printf 'external\n' > "$WO_EXT"
runx "bridge external work-order -> 2" 2 env "PATH=$MOCK_PATH" bash "$BRIDGE" --work-order "$WO_EXT" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
mkdir -p "$REPO/docs-wo"; printf '# unique\nIn scope: x\n' > "$REPO/docs-wo/UNIQUEWO123.md"
runx "bridge work-order by ID (dry-run) -> 0" 0 env "PATH=$SAFE_PATH" bash "$BRIDGE" --work-order "UNIQUEWO123" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)" --dry-run
assert_contains "ID resolves + dry-run marker" "DRY-RUN"

# option-like selector value must be refused before any git call
runx "bridge option-like selector -> 2" 2 env "PATH=$MOCK_PATH" bash "$BRIDGE" --work-order "$WO" --commit "-x" --repo "$REPO" --evidence-dir "$(ev)"

# secret scan: fail closed, override with --allow-secrets
WO_SECRET="${REPO}/secret-wo.md"
printf '# WO\naws_secret_access_key = AKIA1234567890ABCDEF\n' > "$WO_SECRET"
runx "bridge secret in work-order -> 50" 50 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$WO_SECRET" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
runx "bridge secret + --allow-secrets -> 0" 0 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$WO_SECRET" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)" --allow-secrets
rm -f "$WO_SECRET"

# secret IN THE DIFF: must abort before persisting, leave no secret on disk;
# with --allow-secrets it proceeds but the diff/prompt are redacted.
REPO3="${WORK}/repo3"; mkrepo_with_change "$REPO3"
printf '# WO3\nIn scope: x\n' > "$REPO3/wo.md"
printf 'aws_secret_access_key = AKIA1234567890ABCDEF\n' > "$REPO3/leak.txt"
git_here "$REPO3" add leak.txt wo.md; git_here "$REPO3" commit -q -m 'commit with secret'
EVAB="${WORK}/ev-abort"; rm -rf "$EVAB"
runx "bridge secret in diff -> 50" 50 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$REPO3/wo.md" --commit HEAD --repo "$REPO3" --evidence-dir "$EVAB"
[ ! -d "$EVAB" ] && check "no evidence dir created on secret abort" 0 0 || check "no evidence dir created on secret abort" 0 1

EVRED="$(ev)"
runx "bridge secret in diff + --allow-secrets -> 0" 0 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$REPO3/wo.md" --commit HEAD --repo "$REPO3" --evidence-dir "$EVRED" --allow-secrets
grep -q '<<redacted' "$EVRED/diff.patch" 2>/dev/null && check "diff.patch redacted" 0 0 || check "diff.patch redacted" 0 1
LC_ALL=C grep -q 'AKIA1234567890ABCDEF' "$EVRED/diff.patch" 2>/dev/null && check "raw secret absent in diff.patch" 0 1 || check "raw secret absent in diff.patch" 0 0
LC_ALL=C grep -q 'AKIA1234567890ABCDEF' "$EVRED/prompt.txt" 2>/dev/null && check "raw secret absent in prompt.txt" 0 1 || check "raw secret absent in prompt.txt" 0 0

# multi-line PEM key in the diff: BEGIN..END span must be fully redacted (no body leak)
REPO4="${WORK}/repo4"; mkrepo_with_change "$REPO4"
printf '# WO4\nIn scope: x\n' > "$REPO4/wo.md"
{ printf -- '-----BEGIN RSA PRIVATE KEY-----\n'
  printf 'FAKEKEYBODYLINE0000000000000000\n'
  printf 'FAKEKEYBODYLINE1111111111111111\n'
  printf -- '-----END RSA PRIVATE KEY-----\n'; } > "$REPO4/id_rsa"
git_here "$REPO4" add id_rsa wo.md; git_here "$REPO4" commit -q -m 'add key'
runx "bridge PEM key in diff -> 50" 50 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$REPO4/wo.md" --commit HEAD --repo "$REPO4" --evidence-dir "$(ev)"
EVPEM="$(ev)"
runx "bridge PEM + --allow-secrets -> 0" 0 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$REPO4/wo.md" --commit HEAD --repo "$REPO4" --evidence-dir "$EVPEM" --allow-secrets
LC_ALL=C grep -q 'FAKEKEYBODYLINE' "$EVPEM/diff.patch" 2>/dev/null && check "PEM body redacted in diff.patch" 0 1 || check "PEM body redacted in diff.patch" 0 0
LC_ALL=C grep -q 'FAKEKEYBODYLINE' "$EVPEM/prompt.txt" 2>/dev/null && check "PEM body redacted in prompt.txt" 0 1 || check "PEM body redacted in prompt.txt" 0 0

# lowercase PEM header: detection is case-insensitive, so span redaction must be too
REPO5="${WORK}/repo5"; mkrepo_with_change "$REPO5"
printf '# WO5\nIn scope: x\n' > "$REPO5/wo.md"
{ printf -- '-----begin rsa private key-----\n'
  printf 'LOWERCASEKEYBODY000000000000\n'
  printf 'LOWERCASEKEYBODY111111111111\n'
  printf -- '-----end rsa private key-----\n'; } > "$REPO5/id_lc"
git_here "$REPO5" add id_lc wo.md; git_here "$REPO5" commit -q -m 'add lc key'
EVLC="$(ev)"
runx "bridge lowercase PEM + --allow-secrets -> 0" 0 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$REPO5/wo.md" --commit HEAD --repo "$REPO5" --evidence-dir "$EVLC" --allow-secrets
LC_ALL=C grep -q 'LOWERCASEKEYBODY' "$EVLC/diff.patch" 2>/dev/null && check "lowercase PEM body redacted in diff.patch" 0 1 || check "lowercase PEM body redacted in diff.patch" 0 0
LC_ALL=C grep -q 'LOWERCASEKEYBODY' "$EVLC/prompt.txt" 2>/dev/null && check "lowercase PEM body redacted in prompt.txt" 0 1 || check "lowercase PEM body redacted in prompt.txt" 0 0

# redaction must NOT over-mask: unrelated lines and prose mentioning "private key"
# (without armored dashes) stay visible; only the real PEM body is redacted.
REPO6="${WORK}/repo6"; mkrepo_with_change "$REPO6"
printf '# WO6\nIn scope: x\n' > "$REPO6/wo.md"
{ printf 'UNRELATED_SENTINEL_KEEP_ME\n'
  printf 'this text mentions begin my private key as prose without dashes\n'
  printf -- '-----BEGIN RSA PRIVATE KEY-----\n'
  printf 'PEMBODYSENTINEL_SECRET_0000\n'
  printf -- '-----END RSA PRIVATE KEY-----\n'
  printf 'ANOTHER_UNRELATED_SENTINEL_KEEP\n'; } > "$REPO6/mixed.txt"
git_here "$REPO6" add mixed.txt wo.md; git_here "$REPO6" commit -q -m 'mixed sentinels + key'
EVMX="$(ev)"
runx "bridge mixed sentinels + --allow-secrets -> 0" 0 env "PATH=$MOCK_PATH" "MOCK_CODEX_MODE=approve" bash "$BRIDGE" --work-order "$REPO6/wo.md" --commit HEAD --repo "$REPO6" --evidence-dir "$EVMX" --allow-secrets
LC_ALL=C grep -q 'PEMBODYSENTINEL_SECRET' "$EVMX/prompt.txt" 2>/dev/null && check "PEM body redacted (mixed)" 0 1 || check "PEM body redacted (mixed)" 0 0
LC_ALL=C grep -q 'UNRELATED_SENTINEL_KEEP_ME' "$EVMX/prompt.txt" 2>/dev/null && check "unrelated line 1 visible" 0 0 || check "unrelated line 1 visible" 0 1
LC_ALL=C grep -q 'ANOTHER_UNRELATED_SENTINEL_KEEP' "$EVMX/prompt.txt" 2>/dev/null && check "unrelated line 2 visible" 0 0 || check "unrelated line 2 visible" 0 1
LC_ALL=C grep -q 'begin my private key as prose' "$EVMX/prompt.txt" 2>/dev/null && check "prose 'private key' line visible" 0 0 || check "prose 'private key' line visible" 0 1

# binary / NUL work order is refused
printf 'binary\000content\n' > "$REPO/binwo.md"
runx "bridge binary/NUL work-order -> 2" 2 env "PATH=$MOCK_PATH" bash "$BRIDGE" --work-order "$REPO/binwo.md" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)"
rm -f "$REPO/binwo.md"

# relative work-order path must resolve against --repo, not the caller's CWD
set +e
OUT_LAST="$(cd "$WORK" && env "PATH=$SAFE_PATH" bash "$BRIDGE" --work-order docs-wo/UNIQUEWO123.md --commit HEAD --repo "$REPO" --evidence-dir "$(ev)" --dry-run 2>&1)"; rc=$?
set -e
check "bridge relative WO resolved against repo (outside cwd) -> 0" 0 "$rc"

# empty diff: fresh repo with a single commit, nothing staged
REPO2="${WORK}/repo2"; mkdir -p "$REPO2"
git_here "$REPO2" init -q
printf 'x\n' > "$REPO2/a.txt"; git_here "$REPO2" add a.txt; git_here "$REPO2" commit -q -m init
printf '# WO2\n' > "$REPO2/wo.md"
runx "bridge empty diff (staged) -> 4" 4 env "PATH=$MOCK_PATH" bash "$BRIDGE" --work-order "$REPO2/wo.md" --staged --repo "$REPO2" --evidence-dir "$(ev)"

# dry run with an explicit path
runx "bridge dry-run -> 0" 0 env "PATH=$SAFE_PATH" bash "$BRIDGE" --work-order "$WO" --commit HEAD --repo "$REPO" --evidence-dir "$(ev)" --dry-run
assert_contains "dry-run marker" "DRY-RUN"

echo
# ---------------------------------------------------------------------------
echo "--- installer / verify / uninstall ---"

# fresh empty git repo
T1="${WORK}/t1"; mkdir -p "$T1"; git_here "$T1" init -q
runx "install fresh repo -> 0" 0 env "PATH=$SAFE_PATH" bash "$INSTALL" "$T1"
runx "verify fresh install -> 0" 0 env "PATH=$SAFE_PATH" bash "$VERIFY" "$T1"
[ -f "$T1/.claude/skills/orion-maestro/SKILL.md" ] && check "SKILL.md installed" 0 0 || check "SKILL.md installed" 0 1

# existing .claude with unrelated config preserved
T2="${WORK}/t2"; mkdir -p "$T2/.claude"; git_here "$T2" init -q
printf 'KEEP-ME\n' > "$T2/.claude/settings.json"
mkdir -p "$T2/.claude/skills/other-skill"
printf 'other\n' > "$T2/.claude/skills/other-skill/SKILL.md"
runx "install into existing .claude -> 0" 0 env "PATH=$SAFE_PATH" bash "$INSTALL" "$T2"
grep -q KEEP-ME "$T2/.claude/settings.json" && check "existing settings.json preserved" 0 0 || check "existing settings.json preserved" 0 1
[ -f "$T2/.claude/skills/other-skill/SKILL.md" ] && check "sibling skill preserved on install" 0 0 || check "sibling skill preserved on install" 0 1

# collision without --force refused, with --force overwrites
runx "install collision no --force -> 4" 4 env "PATH=$SAFE_PATH" bash "$INSTALL" "$T1"
runx "install collision --force -> 0"    0 env "PATH=$SAFE_PATH" bash "$INSTALL" "$T1" --force
runx "verify after --force reinstall -> 0" 0 env "PATH=$SAFE_PATH" bash "$VERIFY" "$T1"

# install into non-git dir refused
NG="${WORK}/nongit"; mkdir -p "$NG"
runx "install non-git dir -> 3" 3 env "PATH=$SAFE_PATH" bash "$INSTALL" "$NG"

# symlink install
T3="${WORK}/t3"; mkdir -p "$T3"; git_here "$T3" init -q
runx "install --symlink -> 0" 0 env "PATH=$SAFE_PATH" bash "$INSTALL" "$T3" --symlink
[ -L "$T3/.claude/skills/orion-maestro" ] && check "symlink created" 0 0 || check "symlink created" 0 1
runx "verify symlink install -> 0" 0 env "PATH=$SAFE_PATH" bash "$VERIFY" "$T3"

# uninstall preserves unrelated files
runx "uninstall (existing .claude) -> 0" 0 env "PATH=$SAFE_PATH" bash "$UNINSTALL" "$T2" --force
[ ! -e "$T2/.claude/skills/orion-maestro" ] && check "orion-maestro removed" 0 0 || check "orion-maestro removed" 0 1
grep -q KEEP-ME "$T2/.claude/settings.json" && check "settings.json survived uninstall" 0 0 || check "settings.json survived uninstall" 0 1
[ -f "$T2/.claude/skills/other-skill/SKILL.md" ] && check "sibling skill survived uninstall" 0 0 || check "sibling skill survived uninstall" 0 1

# uninstall when nothing installed
T4="${WORK}/t4"; mkdir -p "$T4"; git_here "$T4" init -q
runx "uninstall nothing-installed -> 0" 0 env "PATH=$SAFE_PATH" bash "$UNINSTALL" "$T4" --force

echo
echo "=== results: ${PASSN} passed, ${FAILN} failed ==="
[ "$FAILN" -eq 0 ] || exit 1
exit 0
