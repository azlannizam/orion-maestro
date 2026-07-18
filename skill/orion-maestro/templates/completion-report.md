# Completion Report: <Work Order ID>

> Structured handoff produced at the end of an Orion–Maestro round. Hand this to
> the next reviewer or fix round. Orion–Maestro STOPS before production deploy.

## Summary

- **Work Order:** `<path or ID>`
- **Repository:** `<git toplevel>`
- **Round:** `<n>`
- **Commit(s):** `<sha(s)>`
- **Codex Verdict:** `<APPROVE | APPROVE WITH FIXES | REJECT | NON-APPROVAL (missing/ambiguous/invalid)>`
- **Evidence:** `<path to .orion-maestro/reviews/... directory>`

## What Was Implemented

<Concise description of the change actually made — in-scope items only.>

## Files Changed

```
<git diff --stat output or file list>
```

## Tests

- **Command(s) run:** `<...>`
- **Result:** `<pass/fail counts; paste the summary line>`
- **New/updated tests:** `<list>`

## Codex Review Outcome

- **Verdict:** `<token>`
- **Required fixes (if APPROVE WITH FIXES / REJECT):**
  1. <fix 1>
  2. <fix 2>
- **Evidence files:** `prompt.txt`, `diff.patch`, `last-message.txt`, `events.jsonl`, `verdict.txt`, `meta.json`

## Scope & Safety Attestation

- [ ] Only in-scope changes were made.
- [ ] No locked document modified without explicit authorization.
- [ ] No secrets included in prompts or evidence.
- [ ] Nothing was merged or deployed by this workflow.

## Next Step

- If `APPROVE`: hand to a human for merge/deploy decision (out of scope here).
- If `APPROVE WITH FIXES`: address the listed fixes, then run another review round.
- If `REJECT` / `NON-APPROVAL`: revise per findings, then run another review round.

## Known Limitations / Open Questions

<Anything the next round should know.>
