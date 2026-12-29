# The Agency - Principal Guide

A guide for human stakeholders (principals) who direct work in The Agency.

For the agent constitution (rules agents must follow), see the root `CLAUDE.md`.

## What is The Agency?

The Agency is a convention-over-configuration system for running multiple Claude Code agents that collaborate on a shared codebase. It provides:

- **Workstreams** - Organized areas of work (features, infrastructure, etc.)
- **Agents** - Specialized Claude Code instances with context and memory
- **Principals** - Human stakeholders who direct work via instructions
- **Collaboration** - Inter-agent communication and handoffs
- **Quality Gates** - Enforced standards via pre-commit hooks

For detailed concept explanations, see `CONCEPTS.md`.

## Core Concepts

### Agents
Each agent has:
- `agent.md` - Identity, purpose, and capabilities

### Workstreams
Workstreams organize related work:
- Sprint directories for planned work
- Multiple agents can work on the same workstream

### Principals
Human stakeholders who provide direction:
- Requests (`REQUEST-principal-XXXX`) - Directed tasks
- Artifacts - Deliverables produced for principals
- Preferences - How they like to work

### Collaboration
Agents communicate via:
- `./agency/tools/dispatch` - Send a message to another agent, and read or answer yours
- `./agency/tools/flag` - Save a quick note for later

## Directory Structure

```
CLAUDE.md                    # Agent constitution (rules agents follow)
claude/
  agents/                    # Agent definitions and context
    captain/                 # The captain - your guide (ships with The Agency)
    collaboration/           # Inter-agent messages
  workstreams/               # Workstream knowledge and sprints
    housekeeping/            # Default workstream
  principals/                # Human stakeholders
  docs/                      # Guides and reference
  logs/                      # Session and activity logs
  claude-desktop/            # Claude Desktop / MCP integration
tools/                       # CLI tools for The Agency
```

## Tools

**Session:**
- `claude --agent AGENT` - Launch an agent
- `/session-resume` - Session restoration
- `./agency/tools/session-backup` - Save session context

**Scaffolding:**
- `./agency/tools/workstream-create` - Add a new workstream
- `./agency/tools/agent-create` - Add a new agent
- `./agency/tools/epic-create` - Plan major work
- `./agency/tools/sprint-create` - Plan sprint work

**Collaboration:**
- `./agency/tools/dispatch create` - Request help
- `./agency/tools/dispatch list` / `./agency/tools/dispatch read <id>` - Read your messages
- `./agency/tools/dispatch reply <id> "message"` - Respond to one

**Quality:**
- `./agency/tools/commit-precheck` - Run quality gates
- `./agency/tools/test-run` - Run tests
- `./agency/tools/code-review` - Automated code review
- `./agency/tools/review-spawn` - Generate review subagent prompts

**Git:**
- `./agency/tools/git-safe-commit` - Create properly formatted commits
- `./agency/tools/git-tag` - Tag work item stages (verifies tests pass)
- `./agency/tools/git-sync` - Push with pre-commit checks

**GitHub:**
- `./agency/tools/gh` - GitHub CLI wrapper (auto token injection + logging)
- `./agency/tools/gh-pr` - PR operations (list, create, merge, etc.)
- `./agency/tools/gh-release` - Release operations (list, create, view)
- `./agency/tools/gh-api` - API operations (REST and GraphQL)

## Terminal Integration

Ghostty tab titles and background color tints update automatically via Claude Code hooks:
- **○ Circle** Available (ready for input, blue tint)
- **◑ Half-circle** Working (processing, green tint)
- **⚠ Triangle** Attention (needs user input, red tint)

These are triggered automatically by the `ghostty-status.sh` hook in `.claude/settings.json`.

See `TERMINAL-INTEGRATION.md` for setup and troubleshooting.

## Permissions

The Agency uses layered permissions:
- **`.claude/settings.json`** - Framework defaults (DO NOT EDIT - versioned with The Agency)
- **`.claude/settings.local.json`** - Your project permissions (gitignored - edit freely)

To add project-specific permissions (git, npm, domains):
```bash
cp .claude/settings.local.json.example .claude/settings.local.json
# Edit to add your permissions
```

See `PERMISSIONS.md` for the full model and examples.

## Secrets - First-Time Setup

These `vault` commands need a separate secret server that is not included. See the note at the top of `REFERENCE-SECRETS.md` for what works today.

If the vault is locked or uninitialized:
```bash
./agency/tools/secret vault unlock    # Unlock for session
./agency/tools/secret vault init      # First-time initialization
```

See `SECRETS.md` for complete reference (vault management, access control, audit logging, migration).

## Starter Packs

Starter packs provide framework-specific conventions:

- `claude/starter-packs/github-ci/` - GitHub CI/CD workflows
- `claude/starter-packs/node-base/` - Node.js base projects
- `claude/starter-packs/posthog-analytics/` - PostHog analytics integration
- `claude/starter-packs/react-app/` - React applications
- `claude/starter-packs/supabase-auth/` - Supabase authentication
- `claude/starter-packs/vercel/` - Vercel deployments

Each pack adds opinionated patterns and enforcement for that ecosystem.

## Getting Help

The captain is always available to help:

```bash
claude --agent captain "I need help with..."
```

For first-time users, try the interactive tour:
```bash
claude --agent captain
# Then type: /agency-welcome
```

## Reference Documentation

- `README.md` - User installation and getting started
- `QUICK-START.md` - Quick start guide
- `CONCEPTS.md` - Detailed concept explanations
- `TERMINAL-INTEGRATION.md` - Ghostty terminal integration
- `PERMISSIONS.md` - Permissions model and examples
- `SECRETS.md` - Complete secrets reference
- `TESTING.md` - Test service configuration and usage
- `PRINCIPALS.md` - Principal management
- `REPO-RELATIONSHIP.md` - How the-agency and the-agency-starter relate
- `STARTER-RELEASE-PROCESS.md` - Starter release workflow and tools
- `CI-TROUBLESHOOTING.md` - CI failure investigation and fixes

---

*The Agency - Multi-agent development, done right.*
