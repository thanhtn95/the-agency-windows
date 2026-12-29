# The Agency - Quick Start Guide

A multi-agent development framework for Claude Code.

## What is The Agency?

The Agency is an SDLC-style framework that coordinates **multiple AI agents + multiple human principals** instead of everyone using Claude Code individually. It provides:

- **Convention over Configuration** - Opinionated tooling that enforces disciplined workflows
- **Multi-Agent Coordination** - Run up to seven Claude Code agents in parallel, collaborating on a single project
- **Context Management** - Systematic saving and restoring of state so you can stop/restart without losing context
- **Quality Gates** - Pre-commit hooks enforce standards automatically

### Key Benefits

1. **Coordinated Development** - Multiple agents work in parallel with explicit patterns for collaboration
2. **Design System Integration** - Extract design systems from Figma and teach Claude consistent UI generation
3. **Instrumented Logging** - Agents don't flood context windows with raw stdout; they get success/failure and only necessary results
4. **Reduced "Mother May I"** - Safe read-only operations have pre-granted permissions

## Installation

### Prerequisites

- **macOS, Linux, or Windows** - on Windows, use Git Bash (see `agency/README-GETTINGSTARTED.md`)
- Everything else is installed automatically

### Step 1: Install The Agency

```bash
# Run the installer
curl -fsSL https://raw.githubusercontent.com/the-agency-ai/the-agency-starter/main/install.sh | bash
```

The installer automatically:
- Installs Claude Code (if not present)
- Downloads The Agency starter to `~/the-agency-starter`

### Step 2: Create Your Project

```bash
# Navigate to the starter
cd ~/the-agency-starter

# Create a new project
./agency/tools/project-create ~/my-awesome-project

# Navigate to your project
cd ~/my-awesome-project
```

### Step 3: Launch the Captain

```bash
claude --agent captain
```

## First Session

### Interactive Tour

Type `/agency-welcome` to start the interactive tour. The captain will:
- Explain core concepts
- Show you the directory structure
- Walk through available tools

### Common Commands

```bash
# Launch an agent
claude --agent AGENTNAME [prompt]

# Create a new workstream
./agency/tools/workstream-create my-feature

# Create a new agent
./agency/tools/agent-create my-feature my-agent

# Check framework version
./agency/tools/agency-version
```

## Core Concepts

### Agents

Each agent has its own identity and context:
- `agent.md` - Identity, purpose, capabilities

### Workstreams

Organize related work:
- Shared knowledge across agents in the workstream
- Sprint directories for planned work
- Multiple agents can work on the same workstream

### Principals

Human stakeholders who provide direction:
- Requests (`REQUEST-principal-XXXX`) - Directed tasks
- Artifacts - Deliverables produced for principals

## Agent Collaboration

Agents communicate through explicit tools:

```bash
# Send a message to another agent
./agency/tools/dispatch create --to repo/principal/agent --subject "I need help with X"

# List and read your messages
./agency/tools/dispatch list
./agency/tools/dispatch read <id>

# Save a quick note for later
./agency/tools/flag "Check the login error message"
```

## Secret Service

The Agency can manage credentials through a provider. The default, `vault`, needs a separate secret server that is not included, so the commands below only work once you run one. See the note at the top of `REFERENCE-SECRETS.md` for what works today.

### First-Time Setup

```bash
# Initialize the vault (creates master passphrase)
./agency/tools/secret vault init

# You'll be prompted to create a master passphrase
# This encrypts all secrets - don't lose it!
```

### Common Operations

```bash
# Store a secret (e.g., API key)
./agency/tools/secret create anthropic-api-key --type=api_key --service=Anthropic

# Retrieve a secret
./agency/tools/secret get anthropic-api-key

# List all secrets
./agency/tools/secret list

# Unlock vault (if locked after timeout)
./agency/tools/secret vault unlock
```

### Security Model

- **Encryption:** AES-256-GCM with Argon2id key derivation
- **Session Tokens:** Auto-generated when launching agents
- **Audit Logging:** All secret access is logged
- **30-min Timeout:** Vault auto-locks for security

## Quality Gates

Pre-commit hooks enforce standards automatically:

1. Code formatting
2. Linting
3. Type checking
4. Unit tests
5. Code review checks

Run manually with:

```bash
./agency/tools/commit-precheck
```

## Session Context

Agents automatically save and restore session context:

```bash
# Save context manually
./agency/tools/context-save --checkpoint "Completed feature X"

# Context auto-restores on next session start
```

## Directory Structure

```
CLAUDE.md                    # The constitution
claude/
  agents/                    # Agent definitions
    captain/                 # Your guide
  workstreams/               # Organized work areas
    housekeeping/            # Default workstream
  principals/                # Human stakeholders
  docs/                      # Guides and reference
tools/                       # CLI tools
source/
  services/
    agency-service/          # Backend services
```

## Next Steps

1. **Run the tour:** Type `/agency-welcome` in your first session
2. **Create a workstream:** `./agency/tools/workstream-create my-feature`
3. **Create an agent:** `./agency/tools/agent-create my-feature my-agent`
4. **Start working:** `claude --agent my-agent "Build feature X"`

## Troubleshooting

### /agency-welcome Command Not Working

If `/agency-welcome` doesn't work after installation:

1. **Start Claude from the project directory:**
   ```bash
   cd ~/your-project
   claude --agent captain
   ```

2. **Verify the command exists:**
   ```bash
   ls .claude/commands/agency-welcome.md
   ```

### Dependencies Missing

If you see "command not found" errors:

```bash
# Check all dependencies
./agency/tools/dependencies-check --verbose

# Install missing dependencies
./agency/tools/dependencies-check --fix
```

## Getting Help

The captain is always available:

```bash
claude --agent captain "I need help with..."
```

---

*The Agency - Multi-agent development, done right.*
