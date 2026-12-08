---
name: github-tracking
description: Issue-first workflow for sk00ks/GallywixEmporium. Use before starting, while doing and when finishing any task in this repo.
---

# GitHub tracking workflow

Issues on `sk00ks/GallywixEmporium` are the live task status. The pinned **Roadmap** issue is the
roadmap. Use `gh api` (REST); `gh issue`/`gh label` may be unavailable.

1. **Find the issue.** Search open and closed issues for the task:
   `gh api -X GET search/issues -f q='repo:sk00ks/GallywixEmporium <words>'`.
   Read it fully, including comments and acceptance criteria.
2. **Create one if none exists** (no need to ask): title in plain words, a Scope section and an
   Acceptance criteria checklist. Labels: `task`/`bug`/`enhancement`, one `priority:*`, one
   `status:*`, `area:*` if it fits. Link it from the Roadmap issue if it is roadmap work.
3. **Start.** Set `status:in-progress` (remove the old `status:*`). Branch `agent/<short-name>`.
4. **Work.** Comment on the issue when something real happens: what you found, what you changed,
   blockers. If the owner must decide or authorize something, add `needs:human` and
   `status:blocked` and say exactly what is needed.
5. **Verify.** Run [docs/preflight.md](../../../docs/preflight.md). Paste the evidence (commands
   and their PASSED/FAILED lines, in-game note or the reason there is none) into an issue comment.
6. **Deliver.** Scoped commit, push the `agent/*` branch, open a PR that says `Closes #N` and
   records every preflight check. Set `status:review`. Never merge, tag, release or force push
   without the owner's explicit approval.
7. **Close** only when every acceptance criterion is verified (normally the merge closes it).
   Harness-only results don't verify in-game criteria: leave those open or split them out.

Never put personal data, real names, secrets, tokens or private messages in issues, commits or PRs.
