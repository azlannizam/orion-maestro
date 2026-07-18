# Orion–Maestro

A standalone, reusable **engineering workflow skill** for Claude Code.

Orion–Maestro turns a **bounded work order** into an implemented change that is
**independently reviewed by Codex** before a human decides on merge or deploy. It
carries the *workflow only* — no product knowledge. Product architecture, work
orders, and authoritative documents stay inside each target repository.

> **Version:** 0.1.0 · **License:** MIT · **Scope:** OM-0 + OM-1

## What it does

1. Receive a bounded work order from the target repository.
2. Read the work order and its declared authoritative documents.
3. Inspect the target repository before editing.
4. Implement only the approved scope.
5. Run the relevant tests.
6. Commit the implementation.
7. Invoke the Codex CLI for an **independent** review.
8. Parse exactly one verdict: `APPROVE` · `APPROVE WITH FIXES` · `REJECT`.
9. Generate a structured handoff for the next review or fix round.
10. **Stop before production deployment.**

A missing, malformed, or ambiguous verdict is **never** treated as approval.

## Install

Into any git repository:

```bash
git clone https://github.com/azlannizam/orion-maestro.git
cd orion-maestro
scripts/install.sh /path/to/target-repo      # copies into .claude/skills/orion-maestro/
scripts/verify-install.sh /path/to/target-repo
```

Existing `.claude/` config and sibling skills are preserved. Uninstall with
`scripts/uninstall.sh /path/to/target-repo` (removes only the skill).

## Use

Author a work order in the target repo (start from
`.claude/skills/orion-maestro/templates/work-order.md`), then let Claude Code run
the `orion-maestro` skill. To request a review by hand after committing:

```bash
.claude/skills/orion-maestro/scripts/run-codex-review.sh \
  --work-order docs/work-orders/PROJ-123.md \
  --commit HEAD
```

The exit code is the verdict: `0` APPROVE, `10` APPROVE WITH FIXES, `20` REJECT;
`30/31/32` fail-closed non-approvals; `40/41` Codex unavailable/failed; `50`
secret detected in inputs. Full table in [docs/USAGE.md](docs/USAGE.md).

## Requirements

- `bash` (macOS 3.2 or newer) and `git`.
- [Codex CLI](https://github.com/openai/codex) on `PATH` for live reviews (not
  required at install time; the bridge fails closed if it is absent).

## Repository layout

```
skill/orion-maestro/   the installable skill (SKILL.md + templates + scripts)
scripts/               install.sh · uninstall.sh · verify-install.sh
tests/                 self-contained validation suite (+ mock Codex)
docs/                  INSTALLATION · USAGE · SECURITY · ARCHITECTURE
```

## Tests

No dependencies, no network, no real Codex:

```bash
bash tests/run-tests.sh
```

Covers the full validation matrix: fresh/existing-`.claude`/collision installs,
missing work order, missing/failing Codex, invalid/ambiguous/valid verdicts, and
uninstall-preserves-unrelated-files.

## Documentation

- [Installation](docs/INSTALLATION.md)
- [Usage](docs/USAGE.md)
- [Security model](docs/SECURITY.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Roadmap — known limitations & OM-2](docs/ROADMAP.md)

## Scope & limits

OM-0/OM-1 is the workflow baseline. **Out of scope:** Claude Code hooks, `/goal`
automation, unattended fix loops, automatic merge/deploy, marketplace/package
publishing, multi-agent concurrency, and any product-specific logic. See
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
