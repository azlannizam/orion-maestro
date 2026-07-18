# Installation

Orion–Maestro installs a single reusable Claude Code skill into a target
repository at `.claude/skills/orion-maestro/`. The installer copies by default so
the skill is portable and self-contained inside the target repo.

## Prerequisites

- `bash` (works on macOS's default bash 3.2 and on bash 4/5)
- `git`
- [Codex CLI](https://github.com/openai/codex) on `PATH` for live reviews.
  The installer and skill do **not** require Codex to be present at install
  time; the review bridge fails closed (never "APPROVE") if Codex is missing.

## Install into a target repository

From a clone of this repository:

```bash
scripts/install.sh /path/to/target-repo
```

This creates `/path/to/target-repo/.claude/skills/orion-maestro/` containing the
skill, its templates, and its scripts. Existing `.claude/` configuration and any
sibling skills are preserved.

### Options

| Flag | Effect |
|------|--------|
| `--force` | Overwrite an existing Orion–Maestro install (collision guard is on by default). |
| `--symlink` | Symlink the skill instead of copying (developer convenience; not recommended for portable installs). |
| `--source <dir>` | Use a different skill source directory. |

## Verify

```bash
scripts/verify-install.sh /path/to/target-repo
```

Checks that `SKILL.md`, both scripts (present, executable, syntactically valid),
and all three templates are in place. Exit code `0` means verified.

## Uninstall

```bash
scripts/uninstall.sh /path/to/target-repo         # prompts for confirmation
scripts/uninstall.sh /path/to/target-repo --force # no prompt
```

Removes **only** `.claude/skills/orion-maestro/`. Other skills, other `.claude/`
configuration, and all product files are left untouched. An empty
`.claude/skills/` (and an empty `.claude/`) is cleaned up; a non-empty one is
preserved.

## What gets installed

```
<target-repo>/.claude/skills/orion-maestro/
├── SKILL.md
├── templates/
│   ├── work-order.md
│   ├── review-order.md
│   └── completion-report.md
├── scripts/
│   ├── run-codex-review.sh
│   └── parse-codex-verdict.sh
└── .orion-maestro-install        # manifest (copy installs only)
```

## Behavior matrix (validated by `tests/run-tests.sh`)

- Fresh empty Git repo → installs cleanly.
- Repo already containing `.claude/` → preserved, skill added alongside.
- Existing install → refused without `--force`, overwritten with `--force`.
- Non-git target → refused (exit 3).
- Uninstall → removes only the skill; unrelated files survive.
