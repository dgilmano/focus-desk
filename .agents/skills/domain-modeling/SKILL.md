---
name: domain-modeling
description: Уточнить понятия Focus Desk и записать согласованные определения в GLOSSARY.md или важные решения в ADR. Использовать при изменении модели предметной области, а не при простом чтении документации.
license: MIT; see LICENSE
---

# Domain Modeling — Focus Desk

Follow the current project `AGENTS.md`. Write concise Russian documentation while preserving established UI labels and product names. Resolve `GLOSSARY.md` and `docs/adr/` relative to the project root, not this skill folder. Read only relevant documentation and code. Reuse existing definitions and documents instead of creating parallel sources of truth.

For Focus Desk, pay particular attention to the relationships between Desk, project, task, subtask, next step, Journal, activity and working session when they are relevant. These are prompts for investigation, not new definitions. Preserve the distinction between recorded activity intervals and Journal/tag estimates. Confirm current behavior from the relevant code and documentation; label proposed changes separately.

Recording a settled definition does not rename UI or code, migrate data, or publish an issue. Only record decisions supported by the conversation or established project rules. Keep unresolved proposals out of the authoritative glossary. Applying this skill for documentation does not authorize a broader implementation change.

Actively build and sharpen the project's domain model as you design. This is the *active* discipline: challenging terms, inventing edge-case scenarios, and writing the glossary and decisions down the moment they crystallise. (Merely *reading* `GLOSSARY.md` for vocabulary is not this skill: that's a one-line habit any skill can do. This skill is for when you're changing the model, not just consuming it.)

## File structure

Most repos have a single [bounded context](https://martinfowler.com/bliki/BoundedContext.html), in the DDD sense:

```
/
├── GLOSSARY.md
├── docs/
│   └── adr/
│       ├── 0001-event-sourced-orders.md
│       └── 0002-postgres-for-write-model.md
└── src/
```

If a `GLOSSARY-MAP.md` exists at the root, the repo has multiple contexts. The map points to where each one lives:

```
/
├── GLOSSARY-MAP.md
├── docs/
│   └── adr/                          ← system-wide decisions
├── src/
│   ├── ordering/
│   │   ├── GLOSSARY.md
│   │   └── docs/adr/                 ← context-specific decisions
│   └── billing/
│       ├── GLOSSARY.md
│       └── docs/adr/
```

Create files lazily: only when you have something to write. If no `GLOSSARY.md` exists, create one when the first term is resolved. If no `docs/adr/` exists, create it when the first ADR is needed.

## During the session

### Challenge against the glossary

When the user uses a term that conflicts with the existing language in `GLOSSARY.md`, call it out immediately. "Your glossary defines 'cancellation' as X, but you seem to mean Y. Which is it?"

### Sharpen fuzzy language

When the user uses vague or overloaded terms, propose a precise canonical term. "You're saying 'account': do you mean the Customer or the User? Those are different things."

### Discuss concrete scenarios

When domain relationships are being discussed, stress-test them with specific scenarios. Invent scenarios that probe edge cases and force the user to be precise about the boundaries between concepts.

### Cross-reference with code

When the user states how something works, check whether the code agrees. If you find a contradiction, surface it: "Your code cancels entire Orders, but you just said partial cancellation is possible. Which is right?"

### Update GLOSSARY.md inline

When a term is resolved, update `GLOSSARY.md` right there. Don't batch these up: capture them as they happen. Use the format in [GLOSSARY-FORMAT.md](./GLOSSARY-FORMAT.md).

`GLOSSARY.md` should be totally devoid of implementation details. Do not treat `GLOSSARY.md` as a spec, a scratch pad, or a repository for implementation decisions. It is a glossary and nothing else.

### Offer ADRs sparingly

Only offer to create an ADR when all three are true:

1. **Hard to reverse**: the cost of changing your mind later is meaningful
2. **Surprising without context**: a future reader will wonder "why did they do it this way?"
3. **The result of a real trade-off**: there were genuine alternatives and you picked one for specific reasons

If any of the three is missing, skip the ADR. Use the format in [ADR-FORMAT.md](./ADR-FORMAT.md).

## Source

Adapted for Focus Desk from [Matt Pocock’s domain-modeling](https://github.com/mattpocock/skills/tree/c31e1691f9d22911b0819d8bf8e4624fdf190a9f/skills/engineering/domain-modeling), revision `c31e1691f9d22911b0819d8bf8e4624fdf190a9f`. MIT license retained in [LICENSE](LICENSE). Local adaptations cover project scope, Russian communication, scoped questioning and documentation; preserve them when updating upstream.
