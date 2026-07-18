# Security Model

Orion–Maestro bridges an implementer (Claude Code) and an independent reviewer
(Codex). The review path crosses a trust boundary, so the design is built around
one principle: **untrusted review output is data, and the verdict fails closed.**

## Trust boundaries

| Component | Trust | Handling |
|-----------|-------|----------|
| Work order + authoritative docs | Trusted inputs (repo-owned) | Read and followed as scope. |
| Git diff under review | Data | Embedded into the reviewer prompt as data. |
| Codex review output | **Untrusted** | Parsed for a verdict only; never executed. |
| Verdict token | **Untrusted** | Strictly validated; fail-closed. |

## Guarantees

### 1. Review output is never executed

`parse-codex-verdict.sh` and `run-codex-review.sh` only read Codex output as
text. They never `eval`, `source`, or run it, and they never write it to a
location that would be executed. Instructions embedded in a diff or in review
text (prompt-injection attempts) cannot change the workflow's behavior or output
contract.

### 2. The verdict fails closed

The parser recognizes exactly three tokens on a dedicated `ORION_VERDICT:` marker
line: `APPROVE`, `APPROVE WITH FIXES`, `REJECT`. Everything else is a
non-approval:

- **No marker line** → exit 30 (missing). Never APPROVE.
- **Marker present, token unrecognized** → exit 32 (invalid). Never APPROVE.
- **Two or more distinct verdicts** → exit 31 (ambiguous). Never APPROVE.
- **Extra prose on the marker line** → invalid (safe), because the whole
  remainder of the line is compared for equality.

Because equality is on the full token, `APPROVE` is never confused with the
longer `APPROVE WITH FIXES`.

### 3. Codex runs read-only and cannot act

The bridge invokes `codex exec --sandbox read-only`. The reviewer cannot write to
the target repository, merge, push, or deploy. The bridge itself never merges or
deploys — those are human decisions, explicitly out of scope.

### 4. Missing or failing Codex is not approval

- Codex not on `PATH` → exit 40.
- Codex command failed (non-zero) → exit 41.
- Codex produced no final message → exit 30.

None of these are ever reported as APPROVE.

### 5. Inputs are validated before they touch git or Codex

- **Work order containment.** The work order must resolve to exactly one
  readable file *inside* the target repository. A path outside the repo, a
  symlink, a missing file, or an ambiguous ID all fail closed (exit 2) — the
  bridge will not embed an arbitrary or external file into the reviewer prompt.
- **No git-option injection.** Diff selector values are refused if they look
  like options (leading `-`) or contain whitespace, and are resolved to real
  commit SHAs with `git rev-parse --verify --end-of-options` *before* any
  `git show`/`git diff`. A value like `--output=/path` can never become a git
  option.

### 6. Evidence stays out of tracked product code

Evidence is written under the repository's git directory
(`<git-common-dir>/orion-maestro/reviews/…`) by default, which git never tracks,
with restrictive permissions (`umask 077`, evidence dirs `chmod 700`). If a
caller overrides `--evidence-dir` into the working tree, the bridge warns when
the path is not git-ignored.

### 7. Secrets are scanned before persist/send, and fail closed

Before the work order and diff are persisted to evidence or sent to Codex, the
bridge scans both (on a secured temp) for obvious secrets: private-key headers,
AWS access keys, Slack tokens, and `api_key`/`password`/`*_secret`/`access_token`
-style assignments. Behavior on a hit:

- **Default:** abort (exit 50). The evidence directory is not created until the
  inputs pass validation, so on abort the temp diff is removed and nothing —
  no diff, prompt, work-order copy, or `codex.stderr` — is written to evidence,
  and nothing is sent. Only the file name is echoed, never the secret.
- **`--allow-secrets`:** proceed, but **redact** the flagged content — single
  matching lines are masked and complete PEM private-key blocks are masked as a
  whole span (BEGIN..END, so the key body is never left exposed) — in both the
  persisted `diff.patch`/`work-order.txt` and the reviewer prompt. A raw secret
  is never written to evidence nor transmitted. `meta.json` records
  `redacted: true`.
- **Binary/NUL inputs** (a work order or diff containing NUL bytes) are refused
  (exit 2): they cannot be safely line-scanned or redacted.

Still: do not place real credentials into a work order or a diff — redaction is a
heuristic safety net, not a guarantee.

## Governance

- The workflow never modifies a locked/architecture document unless the work
  order explicitly authorizes it.
- The workflow never bypasses the target repository's own permissions or
  governance; it operates within them.
- The workflow stops before merge and before production deployment.

## Reporting

This is an OM-0/OM-1 baseline. If you find a way to make the parser or bridge
report APPROVE from absent/malformed/ambiguous output, or to get review text
executed, treat it as a security bug and fix the fail-closed path first.
