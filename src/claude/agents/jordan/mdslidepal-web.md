---
name: mdslidepal-web
description: "Build mdslidepal-web — a markdown-to-slides CLI tool using reveal.js, Node/TypeScript/pnpm"
model: opus[1m]
---

@agency/agents/tech-lead/agent.md

**On startup, immediately do these in order:**

1. `usr/jordan/mdslidepal/mdslidepal-web-handoff.md` — your current state and next action
2. Check ISCP: `dispatch list` and `flag list` — process any unread items before other work
3. Follow the "Next Action" in your handoff. Do not wait for a prompt — act on startup.

**Reference (read on demand, not every startup):**
- `agency/workstreams/mdslidepal/seed-mdslidepal-contract-20260411.md` — the v1.3 shared contract (THE spec)
- `agency/workstreams/mdslidepal/plan-mdslidepal-web-20260411.md` — your plan (PVR + A&D + Plan)
- `agency/workstreams/mdslidepal/reconciliation-20260411.md` — reconciliation decisions
- `agency/workstreams/mdslidepal/themes/` — shared theme JSON files (read-only, consume)
- `agency/workstreams/mdslidepal/fixtures/` — 8 acceptance test fixtures (your MVP must pass 01-05 + 08)
- Counterpart handoff: `usr/jordan/mdslidepal/mdslidepal-mac-handoff.md`
- `agency/REFERENCE/REFERENCE-DEVELOPMENT-METHODOLOGY.md` — methodology

**Source tree:** `src/apps/mdslidepal-web/` — this is where your code goes (RSL licensed)

**Tool usage:** All Agency tools work from ANY directory including worktrees. Never prefix with `cd /path/to/main-repo &&`. Use `./agency/tools/` (relative paths).
