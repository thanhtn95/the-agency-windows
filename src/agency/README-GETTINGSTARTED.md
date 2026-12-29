# Getting Started with The Agency

## Prerequisites

- **Claude Code** CLI installed and authenticated
- **Git** repo initialized (`git init`)
- The Agency framework cloned somewhere on your machine. The default location is `~/code/the-agency/`. The `agency` tool detects its own source location, so any path works — `~/code/the-agency/` is just convention.

### Windows

The framework runs natively on Windows. Install [Git for Windows](https://git-scm.com/download/win), then work from **Command Prompt** or Git Bash. The tools run in the bash that comes with Git for Windows, and the `.cmd` launchers find it for you.

Run this once per machine, from the framework folder:

```bat
agency\tools\platform-setup
```

These three tools have Command Prompt launchers: `agency`, `project-create` and `platform-setup`. In Git Bash, write `./agency/tools/agency` instead of `agency\tools\agency`. In PowerShell, add `.cmd`: `.\agency\tools\agency.cmd`.

It installs the missing tools with `winget` (Python 3.13+, jq, sqlite3, GitHub CLI) and adds `python3`, `jq` and `sqlite3` wrappers to `~/bin` that give the native Windows programs Unix line endings and paths. Restart Claude Code afterwards.

- **Without `jq` the enforcement hooks silently allow everything**, so do not skip this step.
- **Sandbox symlinks** (`sandbox-sync` and the `/sandbox-*` skills) need Developer Mode: Settings > System > For developers.
- **Not available on Windows:** Ghostty tab colors (Ghostty has no official Windows release; the status line works in any terminal) and the macOS/iPad apps.

## Key Concepts (Read First)

Before installing, here are the terms you'll see throughout the docs:

- **Valueflow** — the development lifecycle: `Idea → Seed → Research (MARFI) → Define (PVR) → Design (A&D) → Plan → Implement → Ship → Value`
- **PVR** — Product Vision & Requirements (the *what* and *why*)
- **A&D** — Architecture & Design (the *how* and *why*)
- **MARFI** — Multi-Agent Request for Information (research)
- **MAR** — Multi-Agent Review (multiple agents review every artifact)
- **ISCP** — Inter-Session Communication Protocol (dispatches + flags)
- **QGR** — Quality Gate Report (proof a gate ran)
- **Three-Bucket Pattern** — feedback triage: Disagree, Autonomous, Collaborative
- **Enforcement Triangle** — every capability has tool + skill + hookify rule
- **Hookify** — behavioral rules (block/warn) enforced mechanically

For the full methodology, read `agency/README-THEAGENCY.md`.

## Install

```bash
cd ~/code/my-project
~/code/the-agency/agency/tools/agency init
```

This installs the framework into your repo:
- `claude/` — tools, docs, agent classes, hooks, hookify rules, and methodology
- `.claude/` — settings, skills, agent registrations (Claude Code discovery location)
- `CLAUDE.md` — your project's agent-facing instructions (imports `@agency/CLAUDE-THEAGENCY.md`)
- `usr/{principal}/{agent}/` — agent sandboxes (handoffs, tools, scratch space)

After install, the `agency` tool lives at `./agency/tools/agency` in your project. You can either run it with the relative path or symlink it to your `$PATH`:

```bash
# Run from project (always works)
./agency/tools/agency verify

# Or add to PATH (one-time setup)
ln -s ~/code/my-project/agency/tools/agency ~/.local/bin/agency
agency verify
```

### Install Options

```bash
# Override principal name (defaults to $USER mapping in agency.yaml)
~/code/the-agency/agency/tools/agency init --principal jordan

# Set project name explicitly
~/code/the-agency/agency/tools/agency init --project my-project

# Initialize a different directory
~/code/the-agency/agency/tools/agency init ~/code/other-project
```

## Verify

```bash
./agency/tools/agency verify
```

Checks provider configuration, required files, and directories. Use `--verbose` for detailed output. Run this immediately after install to confirm everything is in place.

## Update

```bash
./agency/tools/agency update
```

Syncs framework files to the latest version from the source repo. Your project-specific files are preserved — protected paths (from the registry) are never overwritten. Settings are merged via array union (new permissions added, existing kept).

Preview changes without applying:
```bash
./agency/tools/agency update --dry-run
```

Run `agency update` periodically (weekly is reasonable). If you've adopted from a collaboration repo (e.g., monofolk), you'll receive release dispatches notifying you of significant changes.

## Permissions Model

The framework ships with broad permissions:
```json
{
  "permissions": {
    "allow": [
      "Bash(*)",
      "Read(**)",
      "Edit(**)"
    ]
  }
}
```

**Why so broad?** The security model is layered:

1. **Project boundary** — agents can read/write within the project, nothing outside it. The project root is the security perimeter.
2. **Hookify rules** — behavioral enforcement happens at the rule layer, not the permission layer. Rules block raw `git commit`, prevent `cd` outside your worktree, force the use of skills over raw tools, enforce QGR receipts, etc. See `agency/README-ENFORCEMENT.md` for the full list (36 rules) and the complete enforcement model.
3. **Git** — version control is the audit trail. Anything an agent does is reviewable.

Narrow permission patterns (the old approach) created friction — every new command triggered a prompt, blocked legitimate work, and didn't actually improve security. Hookify rules enforce intent; permissions enforce scope.

## What You Get

| Directory | What | Example |
|-----------|------|---------|
| `agency/tools/` | CLI tools with logging and telemetry | `dispatch`, `flag`, `handoff`, `git-safe-commit` |
| `agency/hookify/` | Behavioral rules (warn/block) | `hookify.block-git-safe-commit.md` |
| `agency/REFERENCE/REFERENCE-*.md` | Reference docs (injected on demand) | `REFERENCE-QUALITY-GATE.md`, `REFERENCE-ISCP-PROTOCOL.md` |
| `agency/agents/` | Agent class definitions | `captain/agent.md`, `tech-lead/agent.md` |
| `agency/hooks/` | Session lifecycle hooks | `ref-injector.sh` |
| `agency/config/agency.yaml` | Principal mapping, providers, collaboration repos | configured during init |
| `.claude/skills/` | Skills (invoke via `/`) | `/handoff`, `/discuss`, `/define` |
| `.claude/agents/{P}/` | Agent registrations (launch by agent name: `claude --agent captain`) | `jordan/captain.md` |
| `usr/{principal}/{agent}/` | Agent sandbox (slim: tmp/, tools/, history/) | `usr/jordan/captain/` |

## First Session — A Walk-Through

Once installed and verified, your first session looks like this:

1. **Launch the captain:** `claude --agent captain` (in your project root)
2. **The captain greets you.** A bootstrap handoff was written by `agency init`. The captain reads it and greets you on session start — no need to type anything first.
3. **Take the guided tour:** Run `/agency-welcome` for the interactive onboarding (5 paths to choose from based on what you're trying to do). Recommended for first-time adopters.
4. **Or jump straight in:** Tell the captain what you want to build. Use `/discuss` for structured 1B1 capture, then `/define` to create a PVR.
5. **The captain hands the work over.** It does not write your app, not even the first skeleton. It creates an agent for that and gives you a command to run in a second terminal. That agent writes the code in its own worktree.

### Beyond the First Session

Once you've captured an idea and started a PVR:

- **Define it:** `/define` drives the PVR toward completeness via a checklist
- **Design it:** `/design` creates the Architecture & Design (A&D)
- **Plan it:** Once PVR and A&D are stable, the captain creates a Plan with phases and iterations
- **Implement it:** The workstream agent works through iterations in its worktree, running quality gates at every commit boundary
- **Ship it:** Captain manages PRs, pushes to origin, dispatches release notes to consumers

Read `agency/README-THEAGENCY.md` for the full methodology — what each stage does and why.

## Safe Tools — No Raw Git

TheAgency enforces safe alternatives to raw shell commands. The most important:

| Don't use | Use instead | Why |
|-----------|-------------|-----|
| `git commit` | `/git-safe-commit` or `./agency/tools/git-safe-commit` | Runs quality gate, writes QGR receipt |
| `git push` | `/sync` | Only authorized push command — handles branch checks |
| `cp` | `./agency/tools/cp-safe` | Provenance-aware copy with logging |
| `gh pr create` | `/release` | QG + code review before PR creation |

Hookify rules **hard-block** the raw alternatives (not just warn — they cancel the command). Also blocked: `gh pr merge` (use `/pr-merge`) and `gh release create` (use `/post-merge`). See `agency/README-ENFORCEMENT.md` for the full list.

## Branch Protection

The `main` branch requires:

1. **PR approval** — no direct pushes; all merges go through a pull request
2. **Smoke test** — CI must pass before merge

If you're setting up a new repo, enable branch protection on `main` after your first push. See task #11 in the project task list for the exact GitHub settings to configure.

## Your First Release

When you're ready to ship your first feature, follow the release guide at `claude/YOUR-FIRST-RELEASE.md`. It covers: quality gate → commit → PR → merge → dispatch to consumers.

## House Rules

TheAgency has rules. We enforce them mechanically — hooks, hookify rules, quality gates. Not suggestions. Not guidelines. Rules.

Why? Because agents forget prose. Humans forget prose. Mechanical enforcement doesn't forget.

*OFFENDERS WILL BE FED TO THE — CUTE — ATTACK KITTENS!*
