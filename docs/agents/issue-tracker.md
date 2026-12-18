# Issue tracker

**Tracker:** GitHub Issues on `sk00ks/BilgewaterCasino`. They are the single source of truth for
work: what's planned, in progress, blocked or done. Markdown checklists (ROADMAP.md, plan files)
are history and design notes only.

**Roadmap:** one pinned issue titled **Roadmap** (label `roadmap`). It links the open issues in
priority order: gold safety, then bugs and audits, then docs and cosmetic. Don't open a second
one; update it.

**External pull requests:** not a request surface. Only the owner's issues and requests count.

## How work flows

1. **Find or create the issue.** Search open and closed issues first
   (`gh api -X GET search/issues -f q='repo:sk00ks/BilgewaterCasino <words>'`). No match: create
   one with a short problem statement, scope and an acceptance-criteria checklist. Triage it
   ([triage-labels.md](triage-labels.md)). No need to ask first.
2. **Branch.** `agent/<short-name>`, one issue (or a tight group) per branch. Never commit to
   `main`.
3. **Work and record.** Comment on the issue when something real happens: findings, decisions,
   blockers. When the owner must decide or authorize, label `needs:human` + `status:blocked` and
   say exactly what's needed.
4. **Preflight.** Run [quality-gates.md](quality-gates.md). Paste the evidence (commands and
   their PASSED/FAILED lines, the in-game note) on the issue.
5. **Pull request.** Title in plain words; body starts with `Closes #N` and records each
   preflight result. Set the issue to `status:review`. Agents never merge.
6. **Close.** The merge closes the issue. Close by hand only when the acceptance criteria are
   verified and the owner has accepted the work. "Harness only" doesn't verify an in-game
   criterion: split that into its own issue or leave it open.

## Using the API

`gh issue`, `gh label` and `gh pr` use GraphQL, which some agent environments refuse. Use
`gh api repos/sk00ks/BilgewaterCasino/...` (REST). Pinning an issue is GraphQL-only, so agents
that can't use GraphQL ask the owner to pin it in the web page's sidebar.

Never put personal data, secrets or private messages in an issue, comment or PR.

## Bug reports from players

`.github/ISSUE_TEMPLATE/bug_report.yml` is the form players reach from the in-game report box
(`/bilgewater bug`, `ns.BUG_LINKS` in Report.lua). It labels new reports `bug` and
`needs-triage`. Reports with "gold went missing: Yes" go first (gold safety). Ask for the
`/bilgewater bug` text before anything else; never ask a player for their SavedVariables file
(it holds their signing key).
