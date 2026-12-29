# Secrets Management

**CRITICAL: Never commit secrets to the codebase.** Store them with `./agency/tools/secret` (or `/secret` in Claude Code).

Where they go depends on the provider in `agency/config/agency.yaml`:

```yaml
secrets:
  provider: "keyring"  # Options: keyring, doppler, vault
```

| Provider | Where secrets live | Setup |
|----------|--------------------|-------|
| `keyring` | Your operating system's own protected storage (default) | None. On Linux, install `libsecret-tools` |
| `doppler` | Doppler.com, shared with your team | Install the Doppler CLI, configure the project |
| `vault` | A separate secret server | **Not included.** See [The vault provider](#the-vault-provider) |

Projects set up before `keyring` existed say `vault` in their `agency.yaml`. Change it to `keyring` to use the default.

## Quick Reference

```bash
./agency/tools/secret set github-token          # asks for the value
./agency/tools/secret set tls-key < key.pem     # or reads it from a file
./agency/tools/secret get github-token
./agency/tools/secret list
./agency/tools/secret rotate github-token       # replace the value
./agency/tools/secret delete github-token
./agency/tools/secrets-scan                     # look for secrets committed to the repo
```

Use a secret without showing it:

```bash
GH_TOKEN=$(./agency/tools/secret get github-token) gh run list
```

## The keyring provider

- Secrets belong to your user on this computer, and to one project. Worktrees of that project share them.
- Windows protects them with the Data Protection API, macOS with Keychain, Linux with the Secret Service (GNOME Keyring or KWallet).
- Names are listed in `~/.agency/secrets/<project>/`. On Windows the encrypted value is in the same file.
- Any program you run as yourself can read them, including agents. There are no grants and no audit log.
- They are not backed up and do not move to another computer. Keep the originals in a password manager.

## Moving from .env files

1. Add each value: `./agency/tools/secret set anthropic-api-key`
2. Check the names: `./agency/tools/secret list`
3. Change scripts to use `./agency/tools/secret get`
4. Delete the `.env` file, and make sure it is in `.gitignore`

## The vault provider

**Everything below needs a secret server that is not included in this repo or in the original project.** `secret-vault` is only its client. It adds a passphrase, tags, per-agent grants and an audit log. To use it, run a server that offers the API described at the end and set `provider: "vault"`.

### Vault Management

The vault protects all secrets with a master passphrase using Argon2id key derivation and AES-256-GCM encryption.

### Initialization (First Time)

```bash
./agency/tools/secret vault init
```

You'll be prompted to create a master passphrase. This passphrase encrypts all secrets in the vault.

### Unlocking the Vault

```bash
./agency/tools/secret vault unlock    # Unlock for session (30-min timeout)
./agency/tools/secret vault lock      # Lock vault immediately
./agency/tools/secret vault status    # Check vault status
```

The vault automatically locks after 30 minutes of inactivity for security.

### Session Tokens

`secret vault unlock` also creates a session token and prints it. Export it as `VAULT_SESSION_TOKEN` before starting Claude Code to keep the vault accessible during your session without repeated unlocking.

### Creating Secrets

### Basic Usage

```bash
./agency/tools/secret create secret-name --type=TYPE --service=SERVICE
```

You'll be prompted to enter the secret value securely (input is hidden).

### Secret Types

- `api_key` - API keys (Anthropic, OpenAI, GitHub, etc.)
- `token` - Access tokens (OAuth, PAT, etc.)
- `password` - Passwords
- `certificate` - SSL/TLS certificates
- `ssh_key` - SSH private keys
- `generic` - Other sensitive data

### With Description

```bash
./agency/tools/secret create api-key \
  --type=api_key \
  --service=Anthropic \
  --description="Claude API key for production"
```

### From File

```bash
./agency/tools/secret create cert --type=certificate --service=AWS --file=./cert.pem
```

### Retrieving Secrets

### Get Secret Value

```bash
./agency/tools/secret get secret-name
```

**NOTE:** This operation is logged in the audit log for security tracking.

### Show Metadata Only

```bash
./agency/tools/secret show secret-name
```

Shows metadata (type, service, description) without revealing the secret value. Not logged.

### List Secrets

```bash
./agency/tools/secret list                      # List all secrets
./agency/tools/secret list --service=GitHub     # Filter by service
./agency/tools/secret list --type=api_key       # Filter by type
```

### Integration with Tools

### Tagging for Tool Use

Tag secrets for use by specific tools:

```bash
# Tag for GitHub CLI
./agency/tools/secret tag github-token --tool=gh

# Tag for local Agency tool
./agency/tools/secret tag my-secret --local-tool=./agency/tools/gh

# Find secrets by tag
./agency/tools/secret list --tool=gh
```

### Environment Variables

Export secrets as environment variables for scripts:

```bash
# Export for current shell
eval $(./agency/tools/secret env my-token MY_TOKEN)
# Results in: export MY_TOKEN=<secret-value>

# Use in scripts
MY_TOKEN=$(./agency/tools/secret get my-token)
```

### Access Control

### Granting Access

Share secrets with specific agents or principals:

```bash
# Grant read access to an agent
./agency/tools/secret grant my-secret --to=agent:housekeeping --permission=read

# Grant admin access to a principal
./agency/tools/secret grant my-secret --to=principal:jordan --permission=admin
```

**Permission Levels:**
- `read` - Can retrieve secret value
- `write` - Can update secret value
- `admin` - Can grant/revoke access, delete secret

### Revoking Access

```bash
./agency/tools/secret revoke my-secret --from=agent:housekeeping
```

### Listing Grants

```bash
./agency/tools/secret grants my-secret
```

### Audit Logging

All secret access is logged for security compliance.

### View Access Logs

```bash
# View access log for a specific secret
./agency/tools/secret audit my-token

# View all access logs
./agency/tools/secret audit --all

# Filter by date range
./agency/tools/secret audit --since=2026-01-01
./agency/tools/secret audit --since=2026-01-01 --until=2026-01-31
```

**Logged Operations:**
- `get` - Secret value retrieved
- `create` - Secret created
- `update` - Secret value changed
- `delete` - Secret removed
- `grant` - Access granted
- `revoke` - Access revoked

**Not Logged:**
- `show` - Metadata only (no secret value exposed)
- `list` - List operations
- `vault` operations (lock, unlock, status)

### Service Configuration

The Secret Service runs as part of `agency-service` on port 3141.

### Starting the Service

```bash
cd source/services/agency-service
bun run dev
```

### Environment Variables

```bash
SECRET_SERVICE_URL=http://localhost:3141/api/secret
AGENCY_USER=principal:jordan  # or agent:housekeeping
```

### Service Requirements

- **Bun runtime** (for agency-service)
- **SQLite** (built into Bun, no separate install needed)
- **Port 3141** (default, configurable)

### Security Model

### Encryption

- **Algorithm:** AES-256-GCM (Galois/Counter Mode)
- **Key Derivation:** Argon2id (memory-hard, side-channel resistant)
- **Salt:** Unique per-vault, stored with encrypted secrets
- **IV/Nonce:** Unique per-secret, stored with ciphertext

### Master Passphrase

- Used only for key derivation (never stored)
- Minimum length: 12 characters (recommended: 20+)
- Should be unique and not reused from other systems
- Lost passphrase = permanent data loss (no recovery mechanism)

### Session Tokens

- Generated per Claude Code session
- Expire after 30 minutes of inactivity
- Stored only in memory (not persisted)
- Automatically invalidated on session end

### Audit Trail

- All secret access is logged with timestamp, actor, and operation
- Logs are append-only (cannot be modified after creation)
- Stored in SQLite database at `source/services/agency-service/data/secrets.db`

### Best Practices

### Do:
- ✓ Use descriptive names (`github-pat-production`, not `token1`)
- ✓ Add service and description metadata
- ✓ Rotate secrets regularly
- ✓ Grant minimal necessary permissions
- ✓ Review audit logs periodically
- ✓ Use strong, unique master passphrase

### Don't:
- ✗ Commit secrets to git (ever)
- ✗ Share secrets via Slack/email
- ✗ Use `.env` files for secrets
- ✗ Grant broad access (`admin` to everyone)
- ✗ Reuse master passphrase from other systems
- ✗ Store secrets in Claude Code settings files

### Troubleshooting

### Vault Locked

**Error:** "Vault is locked"

**Solution:**
```bash
./agency/tools/secret vault unlock
```

### Vault Uninitialized

**Error:** "Vault not initialized"

**Solution:**
```bash
./agency/tools/secret vault init
```

### Service Not Running

**Error:** "Connection refused" or "ECONNREFUSED"

**Solution:**
```bash
cd source/services/agency-service
bun run dev
```

### Permission Denied

**Error:** "Permission denied for secret: xyz"

**Solution:**
- Verify you have access via `./agency/tools/secret grants xyz`
- Request access from secret owner
- Check `AGENCY_USER` environment variable is set correctly

### Forgotten Master Passphrase

**Recovery:** None. The vault uses encryption with no backdoor. If you forget the master passphrase, all secrets are permanently lost.

**Prevention:**
- Store master passphrase in a password manager
- Consider using enterprise secret management (HashiCorp Vault, AWS Secrets Manager) for critical environments

### API Reference

The Secret Service provides a REST API (used by `./agency/tools/secret`):

```
POST   /api/secret/create      # Create secret
GET    /api/secret/list        # List secrets
GET    /api/secret/get/:id     # Get secret value
POST   /api/secret/update/:id  # Update secret
POST   /api/secret/delete/:id  # Delete secret
GET    /api/secret/show/:id    # Get metadata only
POST   /api/secret/grant       # Grant access
POST   /api/secret/revoke      # Revoke access
GET    /api/secret/grants/:id  # List grants
GET    /api/secret/audit       # Audit logs
POST   /api/secret/vault/init  # Initialize vault
POST   /api/secret/vault/unlock # Unlock vault
POST   /api/secret/vault/lock  # Lock vault
GET    /api/secret/vault/status # Vault status
```

For programmatic access, use the provided `./agency/tools/secret` CLI rather than calling the API directly.

### Related Documentation

- `CLAUDE.md` - Essential commands for agents
- `claude/REFERENCE-PERMISSIONS.md` - How to grant tool permissions
- `source/services/agency-service/README.md` - Service architecture
