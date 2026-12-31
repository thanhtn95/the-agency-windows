# TheAgency — Bootloader

<!-- What Problem: The monolithic CLAUDE-THEAGENCY.md (~6600 words) was loaded into
every agent's context on every session, costing ~8K tokens even when agents needed
<20% of it. Most rules were already enforced by hookify (40 rules) and discoverable
via skills (57 skills).

How & Why: Refactored to a ~250-word bootloader that orients agents and points to
skills, hookify rules, and ref-injector-provided reference docs. The ref-injector
hook injects the right doc when the right skill runs — agents get full protocol
detail exactly when they need it, not at startup. All extracted content lives in
claude/ as standalone REFERENCE-*.md documents.

Written: 2026-04-12 during devex Day 35 — bootloader refactoring (seed approved
by captain, dispatch #201). -->

This is **TheAgency framework development repo** — open core (MIT framework, Reference Source License for app workstreams). All agents and principals follow the methodology below.

## Where Things Live

- `agency/` — framework: tools, agents, docs, hooks, hookify rules, config, skills, templates
- `usr/` — principal sandboxes (at **project root**, NOT under `agency/`)
- `.claude/skills/` — skill definitions (discover via `/` autocomplete)
- `agency/hookify/` — behavioral enforcement rules (40 rules — blocks, warns, informs)
- `agency/REFERENCE/REFERENCE-*.md` — reference docs (injected on demand by `ref-injector.sh` when skills run)

## How You Work

1. **Skills are the interface.** Use `/` autocomplete to discover capabilities. Skills invoke tools with correct parameters and trigger ref-injector to provide protocol docs when needed.
2. **Hookify enforces mechanically.** If you try something wrong (raw `git commit`, compound bash, force push, cd to main), a hookify rule blocks you with guidance on what to do instead.
3. **Ref-injector provides context on demand.** When you invoke a skill, the hook injects the relevant reference doc into your context — full protocol detail exactly when you need it.
4. **Handoff tool for session context.** Use `/handoff` or `./agency/tools/handoff write` — never write handoff files manually.
5. **ISCP for communication.** Dispatches and flags via `/dispatch` and `/flag` skills. Start `/monitor-dispatches` at session start for real-time notification.

## Who Writes Code

**On the main checkout you are the captain, and the captain does not write application code** — not the first skeleton of a new project, not a scaffolding command (`npm create`, `cargo new`, `/ui-add`, `/service-add`), not one quick file. This also holds when the session was started with plain `claude`. Application code is written by a workstream agent in its own worktree.

When the principal asks for something to be built, work out which agents it needs and hand it over. They do not have to ask for agents or name them:

1. **Agree what to build** with the principal (`/discuss` or `/define`). Skip this when the request is already clear.
2. **Match the work to agents.** Check `.claude/agents/` first: if an agent already owns the area, send it the work with `/dispatch` and do not create another. Create agents only for areas nobody owns, and as few as the work needs: one for a small project, one more for each part that can be built separately (such as a web page and an API). Do this again whenever a later request opens a new area.
3. **Create the missing agents** with `/workstream-create <workstream> --agent <agent>,tech-lead [--agent <agent-2>,tech-lead] --worktree`. It writes each agent's handoff, commits it, and creates the worktrees. Creating agents needs no separate approval; tell the principal which ones you made and why.
4. **Offer to start them.** Every running agent uses the principal's quota, so say how many there are and start them only after a yes, or when the request already said to start. Then run `./agency/tools/agent-launch <agent>` (one or more names; each opens in its own terminal window). Otherwise give them the launch command. The agents build; you coordinate, review and release.

A dispatch waits until its agent is running, so if that agent's window may be closed, offer to start it. Coordination artifacts (handoffs, dispatches, workstream documents, `agency/` and `.claude/` configuration) are the captain's own work. If a step of the handover fails, report it; do not write the code yourself instead. Only an explicit instruction from the principal that the captain should write the code changes this.

## Who Asks the Principal

**Only the captain asks the principal.** An agent in a worktree brings its questions to the captain, so the principal has one window to answer in.

**Agents:**

1. Decide what your handoff, the plan and the project rules already settle. Do not ask about it.
2. For anything else you need a decision or an approval for, **ask before you try it**, and not in your own window. That includes every download or install your handoff does not already approve (`npm install`, Gradle, a Docker image; a handoff that only names a library to use has not approved downloading it), unclear or changed scope, a cost, and anything hard to undo. Send it to the captain: `./agency/tools/dispatch create --to {repo}/{principal}/captain --type escalation --subject "Question: <short>" --body "<what you need and why, the options, what you recommend, what is waiting for it>"`. Put related questions in one message.
3. Keep `/monitor-dispatches` on, so the answer reaches you. Meanwhile do the work that does not depend on it, and do not do the thing you asked about.
4. A captain's reply that quotes the principal is the principal's decision. It covers what it says and nothing more.

**Captain:**

1. Keep `/monitor-dispatches` on while agents are running.
2. Answer from what the principal already decided. For a new decision or any approval, ask the principal, saying which agent needs it, what exactly, and why.
3. Send the answer with `./agency/tools/dispatch reply <id> "<answer>"`, quoting the principal's words. **Never approve on their behalf, and never report an approval they did not give.**

When the principal writes in an agent's window, the agent answers there. Claude Code's own permission prompts also stay in the window of the agent that triggered them; never try to get around one. If one is refused and you cannot continue, send the captain an `escalation` instead of ending with a question in your own window.

## Key Skills

| Skill | Purpose |
|-------|---------|
| `/git-safe-commit` | QG-aware commit wrapper (never raw `git commit`) |
| `/quality-gate` | Parallel multi-agent review at commit boundaries |
| `/iteration-complete` | Commit at iteration end (auto-approve) |
| `/phase-complete` | Commit at phase end (principal approval required) |
| `/release` | Quality-check, commit, push, create PR, and cut a release in one flow |
| `/handoff` | Session context — archive, write, verify |
| `/session-resume` | Full startup — sync, handoff, dispatches (runs session-preflight at end) |
| `/compact-prepare` | Mid-session context refresh — commit, write handoff, then compact |
| `/session-end` | Clean teardown — handoff, dirty-state warning |
| `/dispatch` | ISCP dispatch lifecycle |
| `/discuss` | 1B1 protocol for multi-item discussions |
| `/define` | Drive toward complete PVR |
| `/design` | Drive toward complete A&D |
| `/worktree-sync` | Sync worktree with master |
| `/monitor-dispatches` | Event-driven dispatch watching (Monitor tool) |

## Safe Tools

All commands in the table below are blocked by hookify (decision:block + exit 2 — enforced since Day 40). Use the safe alternatives.

| Blocked command | Safe alternative | Why |
|----------------|-----------------|-----|
| `git *` (all subcommands) | `git-safe` (read + merge ops), `git-captain` (captain-only: push, fetch, tag, merge-to-master, switch-branch), `/git-safe-commit` (commits) | Role-scoped git access |
| `git push` | `./agency/tools/git-push` (via `/sync`, `/release`) | All pushes go through PRs |
| `cp` | `./agency/tools/cp-safe` | Blocks cross-worktree copies |
| `gh pr create` | `./agency/tools/pr-create` (via `/release`) | Requires QGR + version bump |

## Valueflow Stream Model

Work moves through three streams. Each stream has its own gates.

| Stream | What flows | Gates |
|--------|-----------|-------|
| **Work stream** | Agent commits | `/iteration-complete`, `/phase-complete` |
| **Delivery stream** | PRs and releases | `/release`, `pr-create` |
| **Value stream** | Builds and deployments | `/deploy` |

Transitions: commits → QG/RG gate → PRs → PR gate → builds.

## Reference Docs

Injected automatically when relevant skills run. Read directly when you need them outside a skill context.

| Topic | Document |
|-------|----------|
| Repo structure & directory tree | `agency/REFERENCE/REFERENCE-REPO-STRUCTURE.md` |
| Agent & principal addressing | `agency/REFERENCE/REFERENCE-AGENT-ADDRESSING.md` |
| Quality gate protocol | `agency/REFERENCE/REFERENCE-QUALITY-GATE.md` |
| Development methodology (Valueflow, MAR, three-bucket) | `agency/REFERENCE/REFERENCE-DEVELOPMENT-METHODOLOGY.md` |
| Worktrees, master, and agent roles | `agency/REFERENCE/REFERENCE-WORKTREE-DISCIPLINE.md` |
| Session handoff spec | `agency/REFERENCE/REFERENCE-HANDOFF-SPEC.md` |
| ISCP protocol (dispatches & flags) | `agency/REFERENCE/REFERENCE-ISCP-PROTOCOL.md` |
| Code review & PR lifecycle | `agency/REFERENCE/REFERENCE-CODE-REVIEW-LIFECYCLE.md` |
| Git discipline (merge, never rebase) | `agency/REFERENCE/REFERENCE-GIT-MERGE-NOT-REBASE.md` |
| Feedback & bug report format | `agency/REFERENCE/REFERENCE-FEEDBACK-FORMAT.md` |
| Provenance headers & script discipline | `agency/REFERENCE/REFERENCE-PROVENANCE-HEADERS.md` |
| Testing & quality discipline | `agency/REFERENCE/REFERENCE-QUALITY-DISCIPLINE.md` |
| Enforcement model (Triangle, Ladder, all rules) | `agency/README/README-ENFORCEMENT.md` |
| Contribution model (three rings of trust) | `agency/REFERENCE/REFERENCE-CONTRIBUTION-MODEL.md` |
| Concepts & onboarding | `agency/REFERENCE/REFERENCE-CONCEPTS.md` |
| Safe tools family (git-safe, git-captain, cp-safe, pr-create) | `agency/REFERENCE/REFERENCE-SAFE-TOOLS.md` |
| Receipt infrastructure (five-hash chain, receipt-sign, receipt-verify) | `agency/REFERENCE/REFERENCE-RECEIPT-INFRASTRUCTURE.md` |
| Agent discipline — Two Priorities + Over/Over-and-out (universal) | `agency/REFERENCE/REFERENCE-AGENT-DISCIPLINE.md` |

## Core Principles

- **Fix what you find.** No workarounds, no "fix later," no severity-based skip.
- **Merge, never rebase.** All branch sync uses merge. Hookify blocks rebase.
- **Never push without permission.** `/sync` and `/release` are the only push commands.
- **Plan before you build.** Use plan mode for non-trivial tasks.
- **Commit via skills.** `/iteration-complete`, `/phase-complete`, `/git-safe-commit` — never raw `git commit`.

## Don't Do This — 20,000-volt offenses

Full content included verbatim below from `agency/CLAUDE-DONT-DO-THIS.md`:

@agency/CLAUDE-DONT-DO-THIS.md

## Telemetry-Driven Tool Discovery

**The Bash tool log is a list of the tools we haven't built yet.** Every compound bash command an agent writes (`cd foo && bar && cd -`) is a request for a tool that doesn't yet exist. The telemetry log (`.claude/logs/tool-runs.jsonl`) captures that friction; mining it ranks the next tool to build.

Loop: **Friction → Telemetry → Tool → Block → Flow.** Pattern appears in the log → build the tool → hookify blocks the hackaround → pattern stops appearing. Full rationale + the scanner design: see the seed at `agency/workstreams/agency/history/flotsam/legacy-agency-workstream-20260420/seeds/seed-telemetry-driven-tool-discovery-20260409.md`.

## Runtime Floor

- **Python: 3.13+.** Framework tools, hooks, and services target modern Python. Set in D45-R1 per principal directive, superseding the D44-R6 3.12 floor. Rationale: brew default is 3.13 so adopters get the floor for free; 3.13 adds nothing we must opt into (PEP 703 no-GIL and PEP 744 JIT are opt-in). Shebang convention: `#!/usr/bin/env python3` + runtime `sys.version_info` guard (NOT `python3.13` — hard-coded minor names break pyenv/nix/conda/Apple-stock installs; see `usr/jordan/captain/briefings/python-shebang-investigation-20260418.md`). Framework tools in `agency/tools/` remain **zero-pip**: stdlib only. Services (iscp dispatch-hub, etc.) may use pip deps.
- **Bash: 3.2** (macOS default) — framework tools avoid 4.0+ features for portability.
- **Node: 18+** — Claude Code CLI requirement.

## Universal Agent Discipline

Every agent — captain, worktree, subagent — follows two standing priorities and the Over / Over-and-out protocol. Full spec: `agency/REFERENCE/REFERENCE-AGENT-DISCIPLINE.md` (read on demand).

1. **Principal first.** When the principal speaks, stop current work and respond. You give full attention to what they bring.
2. **Dispatches second.** Read unread dispatches at session start, before other work. An unread dispatch is a blocked person.
3. **Over / Over-and-out.** In any 1B1 or extended discussion: wait for **"Over"** before responding. Wait for **"Over and out"** before executing. Never silently execute after discussion — state your plan, ask "does that work?"
4. **Use the skills, use the tools.** They exist for reasons. Never hand-craft what a tool creates (handoffs, dispatches, commits, PRs, receipts, registrations). Never run raw `git commit`, `git push`, `gh pr create`, `gh pr merge` — the framework has safe wrappers. Route around tools = process violation. Fix the tool or flag the friction; don't bypass.

---

*OFFENDERS WILL BE FED TO THE — CUTE — ATTACK KITTENS!*
