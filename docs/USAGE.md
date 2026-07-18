# Usage

Orion–Maestro turns a **bounded work order** into an implemented, independently
reviewed change — and stops before merge/deploy. Product knowledge stays in the
target repository; this skill carries only the workflow.

## 1. Author a work order (in the target repo)

Copy the template and fill it in:

```bash
cp .claude/skills/orion-maestro/templates/work-order.md docs/work-orders/PROJ-123.md
```

Keep it bounded and name its authoritative documents. See the template for the
required sections (Objective, Authoritative Documents, In/Out of Scope,
Constraints, Definition of Done, Test Plan).

## 2. Run the workflow with Claude Code

Open Claude Code in the target repository and point it at the work order. The
`orion-maestro` skill will:

1. Read the work order and its authoritative documents.
2. Inspect the repo before editing.
3. Implement only the approved scope.
4. Run the relevant tests.
5. Commit cleanly.
6. Request an independent Codex review.
7. Parse one strict verdict.
8. Produce a structured completion report.
9. Stop before merge/deploy.

## 3. Request a Codex review manually (optional)

After committing the change:

```bash
.claude/skills/orion-maestro/scripts/run-codex-review.sh \
  --work-order docs/work-orders/PROJ-123.md \
  --commit HEAD
```

### Diff selectors (choose exactly one)

| Selector | Reviews |
|----------|---------|
| `--commit <SHA>` | the change introduced by one commit |
| `--range <A..B>` | `git diff A..B` |
| `--base <BRANCH>` | current branch vs a base (`git diff BRANCH...HEAD`) |
| `--staged` | staged changes |

### Options

`--repo <dir>` (default: current git toplevel), `--evidence-dir <dir>`,
`--model <name>`, `--dry-run` (build prompt + diff evidence, print the command
that would run, do not invoke Codex).

### Verdict → exit code

| Exit | Verdict / state | Next step |
|-----:|-----------------|-----------|
| 0  | APPROVE | Write completion report; hand to a human for merge/deploy. |
| 10 | APPROVE WITH FIXES | Address listed fixes; run another round. |
| 20 | REJECT | Revise; run another round. |
| 30 | missing verdict | **Not approved** — investigate evidence, rerun. |
| 31 | ambiguous verdict | **Not approved** — investigate, rerun. |
| 32 | invalid verdict | **Not approved** — investigate, rerun. |
| 40 | Codex unavailable | Install/authenticate Codex, retry. |
| 41 | Codex failed | Read `codex.stderr`, retry. |
| 2/3/4 | usage / not-a-repo / empty diff | Fix the invocation. |

## 4. Parse a captured review directly

```bash
.claude/skills/orion-maestro/scripts/parse-codex-verdict.sh path/to/last-message.txt
# or from stdin:
some-command | .claude/skills/orion-maestro/scripts/parse-codex-verdict.sh -
```

Prints the canonical token and exits with the code above. A missing, malformed,
or ambiguous verdict is **never** treated as APPROVE.

## 5. Evidence

Each review writes to `.orion-maestro/reviews/<timestamp>-<sha>/` in the target
repo (untracked by default):

```
prompt.txt        the exact reviewer prompt (work order + diff, as data)
diff.patch        the reviewed diff
last-message.txt  Codex's final message (parsed for the verdict)
events.jsonl      Codex event stream
codex.stderr      Codex stderr (diagnostics)
verdict.txt       the parsed verdict
meta.json         run metadata
```

Reference this path in the completion report. Never commit evidence into tracked
product code.

## 6. Hand off

Fill in `templates/completion-report.md` with the commit hash, verdict, evidence
path, and any required fixes. That report is the input to the next review or fix
round.
