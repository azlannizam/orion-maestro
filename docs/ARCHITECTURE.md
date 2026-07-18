# Architecture

Orion–Maestro is a **standalone, product-agnostic engineering workflow** packaged
as a single Claude Code skill plus an installer. It holds no product knowledge.
Product architecture, work orders, and authoritative documents live in each
target repository — Orion–Maestro only orchestrates the review loop over them.

## Design goals

1. **Reusable.** Installable into many repositories; depends on none of them.
2. **Bounded.** Work is defined by a scoped work order, not open-ended.
3. **Independently reviewed.** A second agent (Codex) reviews before a human
   decides on merge/deploy.
4. **Fail closed.** Absent/malformed/ambiguous review output is never approval.
5. **Portable.** Pure `bash` (3.2-compatible) + `git`. No runtime dependencies,
   no package manager, no network except Codex itself.

## Repository layout

```
orion-maestro/
├── README.md            overview + quickstart
├── LICENSE              MIT
├── VERSION              semantic version (0.1.0)
├── skill/orion-maestro/ the installable skill (this is what ships)
│   ├── SKILL.md         the workflow Claude Code loads and follows
│   ├── templates/       work-order / review-order / completion-report
│   └── scripts/         run-codex-review.sh, parse-codex-verdict.sh
├── scripts/             installer tooling (install/uninstall/verify)
├── tests/               self-contained validation suite + mock Codex
└── docs/                installation / usage / security / architecture
```

The `skill/orion-maestro/` subtree is the deliverable that gets copied into a
target repo's `.claude/skills/orion-maestro/`. Everything else is repo tooling.

## Components

### The skill (`SKILL.md`)

Encodes the 10-step workflow and the non-negotiable boundaries (scope = work
order; authoritative docs are binding; Codex output is data; fail closed; stop
before production; no secrets). Claude Code loads it when a target repo hands it
a work order.

### Review bridge (`run-codex-review.sh`)

Runs from the target repository. Responsibilities:

1. Resolve the target repo (must be a git repo) and the work order — which must
   resolve to exactly one readable file *contained in the repo* (path or ID);
   external paths and symlinks are refused.
2. Validate the diff selector (reject option-like values) and resolve it to real
   commit SHAs with `git rev-parse --end-of-options` before computing the diff.
3. On a secured temp (before persisting anything): refuse binary/NUL inputs, and
   scan the work order and diff for secrets — abort (exit 50) on a hit, or with
   `--allow-secrets` proceed with the flagged lines and complete PEM key spans
   redacted in both evidence and prompt.
4. Build a reviewer prompt that embeds the work order and diff **as data**, with
   a strict output contract (one final `ORION_VERDICT:` line).
5. Invoke `codex exec --sandbox read-only`, capturing the final message via
   `-o` and the event stream via `--json`. Evidence is written under the repo's
   git directory (`umask 077`), which git never tracks.
6. Delegate to the parser and propagate its exit code.

Fails closed at every infrastructure edge (Codex missing → 40, Codex failed →
41, no final message → 30, secret detected → 50).

### Verdict parser (`parse-codex-verdict.sh`)

The strict, security-critical core. It fails closed: the review output must end
with exactly one line that equals `ORION_VERDICT: <TOKEN>` (exact case, no
markdown, no trailing punctuation) as the final non-blank line, with no other
marker-looking line anywhere. More than one marker → ambiguous (31); a
decorated/lowercase/unknown/misplaced marker → invalid (32); no marker → missing
(30). Full-string equality means `APPROVE` is never confused with the longer
`APPROVE WITH FIXES`. Only a single, exact, correctly placed token exits
0/10/20; everything else is a non-approval.

### Installer (`scripts/`)

`install.sh` (copy by default, `--symlink` optional, collision-guarded,
`.claude`-preserving), `uninstall.sh` (removes only the skill subtree),
`verify-install.sh` (structural + syntax checks).

## Control flow

```
work order ─▶ read docs ─▶ inspect repo ─▶ implement scope ─▶ run tests
   ─▶ commit ─▶ run-codex-review.sh ─▶ codex exec (read-only)
   ─▶ last-message.txt ─▶ parse-codex-verdict.sh ─▶ verdict + exit code
   ─▶ completion report ─▶ STOP (human decides merge/deploy)
```

## Exit-code contract (shared)

| Code | Meaning |
|-----:|---------|
| 0  | APPROVE |
| 10 | APPROVE WITH FIXES |
| 20 | REJECT |
| 30 | missing verdict (fail closed) |
| 31 | ambiguous verdict (fail closed) |
| 32 | invalid verdict (fail closed) |
| 2  | usage error |
| 3  | not a git repository |
| 4  | invalid revision / empty diff / collision (installer) |
| 5  | skill source missing (installer) |
| 40 | Codex unavailable (fail closed) |
| 41 | Codex command failed (fail closed) |
| 50 | secret detected in inputs (fail closed) |

## Portability notes

Scripts avoid bash-4 features (`mapfile`, associative arrays) and `set -u`
array-expansion pitfalls so they run on macOS's default bash 3.2. Only POSIX
tools shipped with macOS/Linux are used (`git`, `sed`, `grep`, `tr`, `sort`,
`cut`, `paste`, `tar`, `date`).

## Explicitly out of scope (OM-0/OM-1)

Claude Code hooks, `/goal` automation, unattended fix loops, automatic merge or
deploy, plugin-marketplace/package-manager publishing, multi-agent concurrency,
and any product-specific implementation logic.
