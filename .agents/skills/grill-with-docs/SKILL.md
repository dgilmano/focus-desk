---
name: grill-with-docs
description: Уточнить идею, функцию или дизайн Focus Desk через вопросы с рекомендациями и зафиксировать согласованные термины и существенные решения. Запускается явно для обсуждения перед реализацией.
license: MIT; see LICENSE
---

# Grill with Docs — Focus Desk

Read and apply [grilling](../grilling/SKILL.md) and [domain-modeling](../domain-modeling/SKILL.md) as one conversation. These are bundled local dependencies; read their files directly. The Focus Desk adaptation below defines the scope of the interview.

## Establish context

- Use the repository root containing this skill as the project root. Follow its current `AGENTS.md`; speak Russian and keep questions and reports brief.
- Read only the relevant parts of `README.md`, existing glossary, decisions and code. Follow the conditional documentation links in `AGENTS.md` for data protection, updates or distribution. Reuse existing decisions; investigate factual questions yourself.
- State what the user wants to accomplish and which behavior or screen is in scope. Distinguish current behavior from proposed behavior. Installing or discussing this skill is not a request to begin an interview.

## Interview

- Start with the material unknowns: user outcome, behavior, trade-offs and acceptance criteria. Ask up to three independent questions per round, each with a recommendation and a short reason. Follow dependent questions only after their prerequisites are settled.
- Reuse answers and authorization already provided. Handle reversible implementation details with judgment; state consequential assumptions. Ask when an unresolved choice changes user-visible behavior, scope, data semantics or a costly-to-reverse decision.
- Use scenarios relevant to the change, rather than a fixed checklist for every task. For example: what happens to a running activity on sleep, or to subtasks when their parent is completed? Look up existing behavior before asking for a decision.
- Resolve only the requested change. Keep optional future ideas separate so they do not extend the interview indefinitely.

## Focus Desk constraints

- Preserve the existing `FocusDeskCore` / `FocusDeskApp` boundaries and native SwiftUI/AppKit patterns. Follow the project's current platform and release priorities.
- For UI work, apply the design requirements in `AGENTS.md`. Agree on a user scenario and a way to judge the whole screen. Any later substantial redesign needs the specified full-window screenshot and approval before integration. Use an isolated development/test workspace for visual checks.
- For persistence or time behavior, apply `docs/data-protection.md` and the current project rules. Keep measured activity intervals distinct from Journal/tag estimates. Treat cloud sign-in as a placeholder unless implementation evidence establishes otherwise. Use test data, never the owner's working database.

## Capture and finish

- Document settled terms and qualifying decisions with `domain-modeling`; create files only when there is an actual definition or decision to record. Use project-root paths, not this skill's directory. Keep implementation details out of the glossary and feature detail out of `AGENTS.md`.
- End with a short brief: intended outcome, agreed behavior, out-of-scope items, acceptance criteria and remaining material questions. Cite any local documents created or updated. Reuse a relevant feature document when one exists; create a new feature specification only if requested.
- The discussion is complete when the scoped decisions are settled and the user has confirmed the shared understanding; an existing explicit confirmation counts. Do not repeat approvals. A discussion request authorizes its local documentation, not implementation, commits, issue publication or a release. Continue implementation only when it is already requested or subsequently authorized; retain any separate project design gate.

## Source

Adapted for Focus Desk from [Matt Pocock’s grill-with-docs](https://github.com/mattpocock/skills/tree/c31e1691f9d22911b0819d8bf8e4624fdf190a9f/skills/engineering/grill-with-docs), revision `c31e1691f9d22911b0819d8bf8e4624fdf190a9f`. MIT license retained in [LICENSE](LICENSE). Local adaptations cover project scope, Russian communication, scoped questioning and documentation; preserve them when updating upstream.
