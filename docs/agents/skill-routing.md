# Skill routing

Which of Matt Pocock's skills to use for which job. They're linked into `.claude/skills/` on the
owner's PC (see [.claude/AGENTS.md](../../.claude/AGENTS.md)); cloud sessions don't have them
and follow these docs directly. The vendored security skills (bottom of this page) are committed, so
every clone has them.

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

## Security work: vendored skills

Vetted copies, committed under `.claude/skills/` (source and commit in
[VENDORED.md](../../.claude/skills/VENDORED.md)). Each folder's `VENDOR-NOTES.md` says what was cut.
None of them installs or fetches anything; tools they mention (Semgrep, luacheck, selene, busted)
need the owner's yes first.

| Job | Skill |
|---|---|
| Threat-model the addon or a feature (comms, money, fairness) | `threat-modeling` |
| Security review of a diff before the PR | `differential-review`, then `security-review` |
| Is this finding real? | `fp-check`, `vulnerability-triage-brocards` |
| Found one bug: find its siblings | `variant-analysis` |
| Deep pass over a module before auditing it | `audit-context-building` |
| API or config that is easy to misuse (wire formats, slash commands, defaults) | `sharp-edges`, `insecure-defaults` |
| Design principles for a new protocol or money path | `secure-by-design`, `defense-in-depth`, `least-privilege-and-mediation`, `simplicity-and-isolation` |
| Hardening checklist | `security-and-hardening` |
| Secrets in the repo, SavedVariables keys, release tokens | `secrets-detection-patterns`, `secrets-management` |
| CI, packager, release pipeline, Actions pinning | `pipeline-security` |
| Review AI-written code | `ai-code-review` |
| Fuzz/property tests for engines, wire parsing, ledger | `property-based-testing` (with the Fengari harness) |
| A rule for a pattern search | `semgrep-rule-creator` (Semgrep install needs the owner's yes) |
| Stress-test a risky decision with a fresh reviewer | `doubt-driven-development` |
| Write a CONSTRAINTS.md quality bar | `constraint-driven-development` |
| Vet a new third-party skill before vendoring it | `skill-scanner` |

`security-review` and `code-review` share names with Claude Code's built-in commands; the project
skill is the one in `.claude/skills/`.

## Addon-specific notes for every skill

- Tests run through `node run.js` from `tools/`, which exits 0 on Lua errors: grep for
  `LUA ERROR` and `PASSED`.
- "Done" in a skill means harness-verified unless the owner saw it in game. Say which.
