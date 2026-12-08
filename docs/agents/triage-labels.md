# Triage labels

Matt Pocock's default triage vocabulary, unchanged. The repo's labels already use the canonical
names, so no mapping is needed.

| Role | Label | Meaning |
|---|---|---|
| Category | `bug` | Something isn't working |
| Category | `enhancement` | New feature or request |
| State | `needs-triage` | The owner still needs to evaluate it |
| State | `needs-info` | Waiting on the reporter for more information |
| State | `ready-for-agent` | Fully specified; an agent can pick it up unattended |
| State | `ready-for-human` | Needs a person to implement or judge (in-game tests, art, decisions) |
| State | `wontfix` | Will not be actioned |

## Three separate things

These answer different questions. Don't use one to stand in for another.

1. **Triage state** (table above): *is it understood and who can do it?* One state label.
2. **Execution status** (`status:backlog`, `status:ready`, `status:in-progress`,
   `status:blocked`, `status:review`): *where is the work right now?* One status label.
   `priority:high|normal|low` sets the order.
3. **Release approval**: *may it ship?* Never a label. Only the owner's explicit yes, given for
   each merge to `main`, tag, release or upload, grants it. An issue at `status:review` or a PR
   with green checks is not approval.

## Other labels in the repo

`task` (scoped work with acceptance criteria), `verification` (establish facts before assuming a
defect), `decision`, `needs:human` (the owner must decide, authorize or supply something),
`roadmap` (the pinned Roadmap issue only), `area:*` (workstream), plus GitHub's defaults
(`documentation`, `duplicate`, `question`, `invalid`, `good first issue`, `help wanted`,
`accessibility`). Agents may add or remove these during routine maintenance, but never delete
or rename a label.
