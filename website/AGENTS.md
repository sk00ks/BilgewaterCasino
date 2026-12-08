# AGENTS.md: website/

## Purpose

A local-only stats and spin-verification page (`index.html` with `data.js`/`data.json`,
exported by `tools/export_site.*`).

## Ownership

The owner decides whether it is ever published.

## Local Contracts

- **Local only.** Never upload, deploy or publish it (`tools/upload_site.js` included) without
  the owner's explicit yes.
- Exported data must hold no real player names, character names or account details.

## Work Guidance

Keep it a static page that opens from disk; no build step, no external calls.

## Verification

Open `index.html` locally and check it loads without console errors.

## Child DOX Index

None.
