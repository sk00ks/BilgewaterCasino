# Skill routing

Which of Matt Pocock's skills to use for which job. They're linked into `.claude/skills/` on the
owner's PC (see [.claude/AGENTS.md](../../.claude/AGENTS.md)); cloud sessions don't have them
and follow these docs directly.

## Small direct edits need no skill

A typo, a comment, a one-line fix with an obvious cause, a label or issue update, a doc
correction: just do it (issue first if it changes behaviour), run the preflight, open the PR.
Reach for a skill when the job is unclear, risky (money, fairness, protocol), multi-step, or
the owner asks for one.

## By job

| Job | Skill |
|---|---|
| Not sure which skill | `ask-matt` |
| One-time repo setup for the skills (already done by this setup) | `setup-matt-pocock-skills` |
| New issues to sort, or the owner says "triage" | `triage` |
| A rough idea that needs questions before anything is built | `grill-me` (light), `grill-with-docs` (also updates the glossary) |
| Turn a settled conversation into a spec issue | `to-spec` |
| Break a spec into agent-sized issues | `to-tickets` |
| A decision only the owner can make, as a short questionnaire | `to-questionnaire` |
| Build a `ready-for-agent` issue | `implement` (uses `tdd` and `code-review`) |
| Test-first change at a clear seam (engines, ledger, money flow) | `tdd`, with the Fengari harness as the test runner |
| A bug whose cause isn't obvious (desyncs, misbooked gold, wrong RTP) | `diagnosing-bugs` |
| Review a diff before the PR | `code-review` |
| Write the PR body | the template in [quality-gates.md](quality-gates.md) (there is no `pr` skill in the shared folder) |
| Resolve a merge conflict on an `agent/*` branch | `resolving-merge-conflicts` |
| Block dangerous git commands (force push, reset --hard) in Claude Code | `git-guardrails-claude-code` |
| Try a UI or mechanic idea without committing to it | `prototype` |
| Look something up from primary sources (WoW API, a slot's published stats) | `research` |
| Sharpen terms and decisions | `domain-modeling`, with [domain.md](domain.md) |
| Design a module boundary / find refactors | `codebase-design`, `improve-codebase-architecture` |
| Hand the work to another session | `handoff` |
| After a session: improve the agent setup | `retro` |
| Re-explain something in plain English | `wait-what` |
| Edit AGENTS.md, these docs or a skill | `writing-for-agents` (and do a DOX pass) |

`grilling` is linked because `triage`, `grill-me` and others call it.

## Not linked, and why

- `implement-spec`: runs many subagents in parallel; too costly for a solo addon. Use
  `implement` per issue.
- `wayfinder`: for very large multi-week efforts; the Roadmap issue covers planning here.
- `wizard`: generates bash wizards; the owner's machine is Windows.
- `teach`: multi-session learning, not delivery work. Link it if the owner wants it.
- Writing skills (`writing-beats`, `writing-fragments`, `writing-shape`), TypeScript/web setup (`setup-ts-deep-modules`, `setup-pre-commit`, `migrate-to-shoehorn`, `scaffold-exercises`), `loop-me` and `claude-handoff` (`handoff` covers it): not addon work.

## Addon-specific notes for every skill

- Tests run through `node run.js` from `tools/`, which exits 0 on Lua errors: grep for
  `LUA ERROR` and `PASSED`.
- "Done" in a skill means harness-verified unless the owner saw it in game. Say which.
