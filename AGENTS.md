# AGENTS.md: Bilgewater Casino (root)

This file is the binding contract for the whole repository. Every agent (Claude Code, Codex,
others) follows it. The repository owner is called "the owner" here.

## Purpose

A World of Warcraft: Forever addon (Classic-based client) for provably fair, player-vs-player
slots and table games, plus the node/Lua tooling that tests, simulates and packages it.
What the addon does and its vocabulary: [docs/agents/domain.md](docs/agents/domain.md).

## Ownership

- The owner decides what gets built, merged and released. Agents prepare work on `agent/*`
  branches and pull requests.
- Live task status lives in GitHub Issues on `sk00ks/BilgewaterCasino`, not in Markdown
  ([docs/agents/issue-tracker.md](docs/agents/issue-tracker.md)).
- Each folder below with its own AGENTS.md owns the local details for that folder.

## Local Contracts

### DOX: how these AGENTS.md files work

- **Before editing:** read this root AGENTS.md, then walk from the root to the folder you will
  edit and read every AGENTS.md on the way. Do it fresh each session; don't rely on memory.
  The closest AGENTS.md controls local details. No child AGENTS.md may weaken these root rules.
- **After any meaningful change, do a DOX pass:** update the nearest AGENTS.md that owns the
  change, plus any parent or child it affects; refresh each affected Child DOX Index; delete
  stale or contradicting text. Create a child AGENTS.md when a folder becomes a lasting boundary
  with its own rules (not for every folder).
- Every AGENTS.md uses these sections, short and practical: Purpose, Ownership, Local Contracts,
  Work Guidance, Verification, Child DOX Index.
- AGENTS.md is the single source of rules. There is no CLAUDE.md bridge: Claude Code reads
  AGENTS.md itself when no CLAUDE.md exists. Add a CLAUDE.md only for something specific to
  Claude Code alone, and tell the owner. (A CLAUDE.md anywhere in the tree stops Claude Code
  from reading AGENTS.md by default.)

### Approval boundaries

- **Pre-approved, this repo only, and only after the delivery preflight passes**
  ([docs/agents/quality-gates.md](docs/agents/quality-gates.md)): scoped commits, pushes to
  `agent/*` branches, opening pull requests.
- **Pre-approved:** routine GitHub Issue maintenance: creating issues (after a duplicate check),
  labels, triage, comments with evidence, and closing issues once the work is accepted and
  reviewed.
- **Needs the owner's explicit yes every time:** merging to `main` (or pushing to it), force
  pushes, tags and releases, uploads to CurseForge, Wago or GitHub Releases, anything
  public-facing, anything that costs money, and any other repository. Downloads and installs
  (npm packages, tools, client files) also need a yes.
- **Never** put secrets or API tokens (CurseForge/Wago keys and so on) in docs, memory, issues,
  commits or PRs. Never put personal data there either: real names (the owner's or anyone's),
  real players' character names, e-mail addresses, local paths with user names, private
  messages. Commits use the GitHub noreply address.
- Long-running commands run in the foreground. Nothing started in the background may need to
  outlive your reply.

## Work Guidance

How to pick a skill for a job: [docs/agents/skill-routing.md](docs/agents/skill-routing.md).
Triage labels: [docs/agents/triage-labels.md](docs/agents/triage-labels.md).

Repo-wide rules (folder details are in the child files):
- **No Python.** Use node for scripts. Lua is run through the Fengari harness in `tools/`.
- **Lua 5.1, WoW: Forever client only.** The addon targets the Forever client (Classic-based,
  `## Interface: 16001, 16000`). There are no Retail, Classic Era, Wrath or Cata builds:
  Era (11508) was dropped from the .toc until it is tested there (#80).
- **Games copy real slots' rules and published stats** (RTP, volatility, max win, features,
  buys) but use only original Warcraft names, icons and art; never the original's names,
  characters, art or look. Tune only hidden math; never invent visible mechanics to fix it.
  **Never name the original slot, its studio or the site its tables come from** anywhere in
  the repo (code comments, README, docs, tests, commit and PR text): write "the original" (#81).
- **Don't build new games** unless the owner asks. Pachinko is shelved. Always-online relay
  characters are ruled out. No tax or fee to the author. Prefer warnings over hard limits.
- **Only secure, verifiable designs** (owner, 2026-12-09). No single client may be able to
  manipulate what others see or rely on: balances, stats, boards, reputations and flags rest
  on figures both sides signed (or that every client can recompute), never on one client's
  own count. If a design can't meet that, say so before building it.
- **Gold safety first:** anything that can lose or misbook real gold beats other bugs, which
  beat cosmetic work.
- **Say what was tested where.** "Harness only" and "seen in game" are different claims; every
  issue, PR and report says which.
- **Licence: all rights reserved** (`LICENSE`, copied to `BilgewaterCasino/LICENSE.txt`; keep
  both identical). Never add an open licence or a licence field that says otherwise. Anything
  third-party that is added keeps its own licence file and gets listed under Exceptions in both.
- `ROADMAP.md` holds design notes and the dated change history (it is the changelog). Its
  checklists are not live status.

## Verification

Run the delivery preflight in [docs/agents/quality-gates.md](docs/agents/quality-gates.md)
before every push and record each check's result in the PR description.

## Child DOX Index

| Path | What it owns |
|---|---|
| [BilgewaterCasino/AGENTS.md](BilgewaterCasino/AGENTS.md) | The addon itself: Lua rules, .toc, SavedVariables, protocol and fingerprint |
| [BilgewaterCasino/Libs/AGENTS.md](BilgewaterCasino/Libs/AGENTS.md) | SHA-256 and Ed25519: generated, signature-critical code |
| [tools/AGENTS.md](tools/AGENTS.md) | Fengari harness, tests, simulators, media and packaging scripts |
| [website/AGENTS.md](website/AGENTS.md) | Local-only stats/verification page |
| [.claude/AGENTS.md](.claude/AGENTS.md) | Agent skills: linked (owner's PC) and vetted vendored security skills |
| [docs/agents/](docs/agents/) | Agent configuration docs (not an AGENTS.md boundary) |
