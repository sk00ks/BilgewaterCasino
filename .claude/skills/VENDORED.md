# Vendored skills

Third-party agent skills copied into this repo after vetting. Each skill folder keeps its upstream
licence (`LICENSE`, plus `NOTICE` for Red Hat) and a `VENDOR-NOTES.md` listing every file removed and
every edit. Source + pinned commit below; to update one, repeat the vetting (see
[.claude/AGENTS.md](../AGENTS.md)), never pull upstream straight in.

Vetted 2026-12-08. How: each source fetched shallow at the pinned commit, hooks off, into a quarantine
folder outside the repo; every kept file read in full; scanned with `skill-scanner` (local Node port,
because the upstream scanner is a Python script and no upstream script was run); anything that fetches
URLs, calls external services, installs tools or auto-edits code removed or rewritten; `Write`, `Edit`,
`Task`, `Workflow` and `WebFetch` taken out of `allowed-tools` where present.

| Skill | Source repo | Commit | Upstream path | Licence |
|---|---|---|---|---|
| [sharp-edges](sharp-edges/) | trailofbits/skills | `149d7b21f406` | `plugins/sharp-edges/skills/sharp-edges` | CC-BY-SA-4.0 |
| [differential-review](differential-review/) | trailofbits/skills | `149d7b21f406` | `plugins/differential-review/skills/differential-review` | CC-BY-SA-4.0 |
| [fp-check](fp-check/) | trailofbits/skills | `149d7b21f406` | `plugins/fp-check/skills/fp-check` | CC-BY-SA-4.0 |
| [property-based-testing](property-based-testing/) | trailofbits/skills | `149d7b21f406` | `plugins/property-based-testing/skills/property-based-testing` | CC-BY-SA-4.0 |
| [semgrep-rule-creator](semgrep-rule-creator/) | trailofbits/skills | `149d7b21f406` | `plugins/semgrep-rule-creator/skills/semgrep-rule-creator` | CC-BY-SA-4.0 |
| [audit-context-building](audit-context-building/) | trailofbits/skills | `149d7b21f406` | `plugins/audit-context-building/skills/audit-context-building` | CC-BY-SA-4.0 |
| [variant-analysis](variant-analysis/) | trailofbits/skills | `149d7b21f406` | `plugins/variant-analysis/skills/variant-analysis` | CC-BY-SA-4.0 |
| [vulnerability-triage-brocards](vulnerability-triage-brocards/) | trailofbits/skills | `149d7b21f406` | `plugins/vulnerability-triage-brocards/skills/vulnerability-triage-brocards` | CC-BY-SA-4.0 |
| [secure-by-design](secure-by-design/) | RedHatProductSecurity/prodsec-skills | `d7014af4efae` | `ge-core/secure-by-design` | Apache-2.0 |
| [defense-in-depth](defense-in-depth/) | RedHatProductSecurity/prodsec-skills | `d7014af4efae` | `module/skills/defense-in-depth` | Apache-2.0 |
| [least-privilege-and-mediation](least-privilege-and-mediation/) | RedHatProductSecurity/prodsec-skills | `d7014af4efae` | `module/skills/least-privilege-and-mediation` | Apache-2.0 |
| [simplicity-and-isolation](simplicity-and-isolation/) | RedHatProductSecurity/prodsec-skills | `d7014af4efae` | `module/skills/simplicity-and-isolation` | Apache-2.0 |
| [insecure-defaults](insecure-defaults/) | RedHatProductSecurity/prodsec-skills | `d7014af4efae` | `module/skills/insecure-defaults` | CC-BY-SA-4.0 (per `NOTICE`) |
| [secrets-detection-patterns](secrets-detection-patterns/) | RedHatProductSecurity/prodsec-skills | `d7014af4efae` | `ge-core/secrets-detection-patterns` | Apache-2.0 |
| [ai-code-review](ai-code-review/) | RedHatProductSecurity/prodsec-skills | `d7014af4efae` | `ge-core/ai-code-review` | Apache-2.0 |
| [threat-modeling](threat-modeling/) | UnitOneAI/SecuritySkills | `70bc259bb01a` | `skills/appsec/threat-modeling` | MIT |
| [pipeline-security](pipeline-security/) | UnitOneAI/SecuritySkills | `70bc259bb01a` | `skills/devsecops/pipeline-security` | MIT |
| [secrets-management](secrets-management/) | UnitOneAI/SecuritySkills | `70bc259bb01a` | `skills/devsecops/secrets-management` | MIT |
| [security-and-hardening](security-and-hardening/) | addyosmani/agent-skills | `57d90c8b288b` | `skills/security-and-hardening` | MIT |
| [doubt-driven-development](doubt-driven-development/) | addyosmani/agent-skills | `57d90c8b288b` | `skills/doubt-driven-development` | MIT |
| [constraint-driven-development](constraint-driven-development/) | addyosmani/agent-skills | `57d90c8b288b` | `skills/constraint-driven-development` | MIT |
| [skill-scanner](skill-scanner/) | getsentry/skills | `a582c51ee29d` | `skills/skill-scanner` | Apache-2.0 |
| [security-review](security-review/) | getsentry/skills | `a582c51ee29d` | `skills/security-review` | CC-BY-SA-4.0 content (OWASP), Apache-2.0 repo |

Full commits: trailofbits/skills `149d7b21f4067765b82e67029730b42d228ef4b4`,
RedHatProductSecurity/prodsec-skills `d7014af4efaeab0710fcb201a2022104717e086b`,
UnitOneAI/SecuritySkills `70bc259bb01abb3015ad2ad859ad5253cbf0bcab`,
addyosmani/agent-skills `57d90c8b288b6d87787e6451f24af6e095ef4488`,
getsentry/skills `a582c51ee29d0f35e6ac321340796f77d43da733`.

## Vetted but not committed: Matt Pocock skills

mattpocock/skills (MIT) at `9169c92c5e536f285f006f878095963b4afc675e`: `tdd`, `diagnosing-bugs`,
`grilling`, `code-review` (paths `skills/engineering/tdd`, `skills/engineering/diagnosing-bugs`,
`skills/productivity/grilling`, `skills/engineering/code-review`). Read in full and scanned: nothing
malicious, nothing that installs or fetches. Notes for whoever uses them:

- `diagnosing-bugs` ships `scripts/hitl-loop.template.sh`, a bash template the agent copies and runs
  to prompt a human step by step. It only reads keyboard input; it runs nothing else.
- `code-review` and `grilling` spawn fresh-context subagents in the same session.
- `tdd` refers to a `codebase-design` skill that is not vendored here.
- `agents/openai.yaml` files are Codex UI metadata.

They are **not** committed under `.claude/skills/`: those four names are Windows junctions to the
owner's shared copy on the owner's PC, and a committed folder with the same name would make
`git pull` write into the shared copy through the junction. They stay provided by the junction; the
shared copy may be a different version from the commit vetted here.
