# Roadmap — Known Limitations & OM-2 Recommendation

This is the OM-0 + OM-1 baseline (version 0.1.0). It deliberately does the small
thing well: one bounded work order, one independent Codex review, one strict
verdict, one structured handoff — stopping before merge/deploy.

## Known limitations (OM-0/OM-1)

1. **Single-round, human-driven loop.** The skill implements one
   implement → review → handoff cycle. Iterating after `APPROVE WITH FIXES` /
   `REJECT` is a human decision each round; there is no automated fix loop
   (out of scope by design).
2. **Codex `exec` is the only review backend.** The bridge targets
   `codex exec --sandbox read-only`. It does not use `codex review`, other
   reviewers, or multiple reviewers, and it does not verify the reviewer's
   identity or model beyond what Codex reports.
3. **Verdict channel is a text contract.** The verdict is a single strict line
   in free-text output. If a future Codex adds a structured/JSON verdict channel,
   the parser should prefer it; today it fails closed on anything non-exact,
   which can turn a genuine-but-messy verdict into a non-approval (safe, but it
   costs a rerun).
4. **Secret scan is heuristic.** The pre-send scan catches common secret shapes
   (private-key headers, AWS keys, Slack tokens, `api_key`/`password`-style
   assignments). It is not exhaustive and can false-positive. By default a hit
   aborts (exit 50) before anything is persisted or sent. `--allow-secrets`
   proceeds but redacts the flagged lines (and complete PEM key spans) in both
   the persisted evidence and the reviewer prompt, so a raw secret is never
   written or transmitted. Binary/NUL inputs are refused (cannot be safely
   line-scanned). The redaction is line/span heuristic, not a guaranteed
   scrubber; keep real secrets out of work orders and diffs.
5. **Work order must live inside the target repo.** External or symlinked work
   orders are refused (an anti-exfiltration boundary). Cross-repo work orders are
   not supported in OM-1.
6. **Diff size is unbounded in the prompt.** Very large diffs are embedded whole;
   there is no chunking, summarization, or token-budget guard yet.
7. **No CI / non-interactive auth guarantees.** Live review needs an
   authenticated Codex CLI on `PATH`. In headless/CI contexts where Codex is
   absent or unauthenticated, the bridge fails closed (40/41) rather than
   degrading gracefully.
8. **Bash/git host assumptions.** Pure `bash` (3.2+) and POSIX tools; not
   validated on Windows outside a POSIX layer.

## Recommendation for OM-2

Prioritize, in order:

1. **Structured verdict channel.** Have the bridge pass `--output-schema` to
   `codex exec` and prefer a machine-checked verdict object, falling back to the
   current strict text line. Removes the "messy-but-genuine → rerun" cost while
   staying fail-closed.
2. **Bounded, resumable fix loop (still human-gated).** Add an OM-2 mode that,
   on `APPROVE WITH FIXES`/`REJECT`, drafts the next round's plan from the review
   findings and pauses for explicit human approval before implementing — never
   fully unattended, never auto-merge. Cap rounds; record each round's evidence.
3. **Reviewer diversity / adversarial verify.** Optionally run N independent
   review passes (or distinct models/lenses) and require agreement, so a single
   lenient pass cannot carry an approval. Keep majority-fail-closed semantics.
4. **Diff budgeting.** Add a size guard: chunk or summarize large diffs and
   `log()` what was omitted, so a huge change never silently reviews only part of
   itself.
5. **Evidence retention & indexing.** A small `reviews/index` and a retention/
   prune policy for the git-dir evidence, plus an optional signed-manifest of
   what was reviewed at which commit.
6. **CI profile.** A documented non-interactive path (service auth, explicit
   `--model`, machine-readable exit contract) for running the review gate in CI —
   still fail-closed, still stopping before deploy.

Everything in OM-2 must preserve the OM-0/OM-1 invariants: Codex output is data,
the verdict fails closed, no secrets leak, and the workflow stops before merge
and production deployment.
