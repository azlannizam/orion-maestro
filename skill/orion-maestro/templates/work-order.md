# Work Order: <ID>

> Fill this out in the **target repository**. Orion–Maestro reads it verbatim.
> Keep it bounded: one clearly-scoped slice of work per order.

## Metadata

- **ID:** `<PROJECT-AREA-NNN>`
- **Repository:** `<git remote or path>`
- **Owner (implementer):** `<who implements>`
- **Reviewer:** `Codex`
- **Date:** `<YYYY-MM-DD>`

## Objective

<One or two sentences: what this work order delivers and why.>

## Authoritative Documents

> Documents the implementer MUST read and treat as binding. Orion–Maestro will
> not invent architecture; it follows these. List paths inside the target repo.

- `<path/to/architecture.md>`
- `<path/to/spec-or-design.md>`
- `<other binding doc>`

## In Scope

> Only these changes are approved. Anything else is out of scope.

- <specific change 1>
- <specific change 2>

## Out of Scope

- <explicitly excluded change>
- Production deployment (Orion–Maestro stops before deploy).
- Merging to the default branch (human decision).

## Constraints & Invariants

- <e.g. do not modify locked architecture docs unless this order authorizes it>
- <e.g. must not break public API X>
- <performance / security / data invariants>

## Definition of Done

- [ ] Only the in-scope changes were made.
- [ ] Relevant tests updated/added and passing.
- [ ] No locked document modified without explicit authorization here.
- [ ] Change committed cleanly with a descriptive message.
- [ ] Independent Codex review requested; verdict recorded.

## Test Plan

<How to run the relevant tests, e.g. `pytest tests/foo` or `npm test -- foo`.>

## Notes for the Reviewer

<Anything Codex should pay special attention to: risk areas, tricky edges.>
