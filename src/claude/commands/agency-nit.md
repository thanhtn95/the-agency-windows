# Add a nit quickly

The user typed: `/agency-nit $ARGUMENTS`

**Purpose:** Quickly capture a minor issue or observation without breaking the user's flow.

Nits are stored as flags, so they work from any worktree and show up in the normal flag queue.

## Behavior

1. If `$ARGUMENTS` is empty, show usage:
   ```
   Usage: /agency-nit <category> <description>

   Example: /agency-nit "Documentation" "README missing install prereqs"
   ```
   Then stop - do not prompt for input.

2. If `$ARGUMENTS` is provided, parse it:
   - If it looks like `"Category" "Description"` (two quoted strings), use those
   - Otherwise, use "General" as category and the full argument as description

3. Save it with the flag tool. Pass the text as one single-quoted argument (write a `'` inside it as `'\''`), so the shell does not interpret anything in it:
   ```bash
   ./agency/tools/flag '[nit:<category>] <description>'
   ```

4. Confirm only if the tool succeeded. If it failed, show its error.

## Output Format

After adding the nit:

```
Nit captured: <category>
Description: <first 60 chars of description>...
See it later with /flag list
```

## Notes

- Keep it fast - don't ask unnecessary questions
- Review saved nits with `/flag list`, or work through them with `/flag-triage`
- Use for minor issues that don't warrant a full bug (`/agency-bug`)
