---
name: grilling
description: Проверить идею или план Focus Desk через предметное интервью, когда пользователь просит обсудить решения, проверить замысел или запускает grill-with-docs.
license: MIT; see LICENSE
---

# Grilling — Focus Desk

Interview the user to reach a shared understanding of the requested change. Follow the current project `AGENTS.md`, use Russian, and keep the exchange concise.

Map the unresolved decisions as a design tree: a decision may depend on earlier answers. Work only on the frontier whose prerequisites are settled. Ask up to three independent questions in one round; number them, give your recommended answer and explain its trade-off briefly. A short "yes" can accept a recommendation. Wait for answers to material choices before asking dependent questions or acting on them.

Facts are your responsibility: inspect the relevant documentation and code instead of asking the user for discoverable information. Use tools available in the session; delegation is optional and must follow the active delegation rules.

Reuse decisions already made in the conversation and project documentation. Use judgment for reversible implementation details and surface consequential assumptions. Ask the user about unresolved choices that affect the product's behavior, scope, data semantics or costly-to-reverse decisions. Avoid silently treating an unanswered question as approval.

After each answer, update the remaining decisions. Stay within the requested change; optional future ideas do not block completion. When material questions are settled, summarize the agreed outcome and acceptance criteria. Finish once the user confirms the shared understanding; an existing explicit confirmation counts. Do not repeat approval requests or start implementation unless the user's request already authorizes it.

## Source

Adapted for Focus Desk from [Matt Pocock’s grilling](https://github.com/mattpocock/skills/tree/c31e1691f9d22911b0819d8bf8e4624fdf190a9f/skills/productivity/grilling), revision `c31e1691f9d22911b0819d8bf8e4624fdf190a9f`. MIT license retained in [LICENSE](LICENSE). Local adaptations cover project scope, Russian communication, scoped questioning and documentation; preserve them when updating upstream.
