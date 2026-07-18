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

### 5. Evidence stays out of tracked product code

Evidence is written under `.orion-maestro/reviews/…` in the target repo. The
bridge drops a `.orion-maestro/.gitignore` containing `*`, so review artifacts
are never accidentally committed into product code.

### 6. Secrets

Do not place credentials, tokens, or secrets into a work order, a diff under
review, or an evidence directory. The bridge embeds the work order and diff into
the reviewer prompt verbatim — treat both as if they will be read by the
reviewer, because they will be.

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
