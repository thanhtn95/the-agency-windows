#!/usr/bin/env bats
#
# Slash commands and agent registrations must point at things that exist.

load 'test_helper'

@test "commands: every tool and /agency- command they mention exists" {
    local missing="" ref file
    for file in .claude/commands/agency*.md; do
        for ref in $(grep -oE '\./[a-z]+/tools/[a-z-]+' "$file" | sort -u); do
            [ -e "$ref" ] || missing="$missing $file:$ref"
        done
        for ref in $(grep -oE '(^|[^a-zA-Z0-9_./-])/agency-[a-z-]+' "$file" | grep -oE 'agency-[a-z-]+' | sort -u); do
            [ -e ".claude/commands/$ref.md" ] || [ -d ".claude/skills/$ref" ] || missing="$missing $file:/$ref"
        done
        if grep -qE '(^|[^.a-zA-Z0-9_/-])claude/' "$file"; then
            missing="$missing $file:claude/"
        fi
    done
    echo "missing:$missing"
    [ -z "$missing" ]
}

@test "agents: every file the registrations point to exists" {
    local missing="" ref file
    for file in .claude/agents/*/*.md; do
        for ref in $(grep -oE '(^@|`(\./)?)(claude|agency|usr|apps|src)/[^` ]+' "$file" | sed -E 's/^[@`]//' | tr -d '\r' | sort -u); do
            [ -e "$ref" ] || missing="$missing $file:$ref"
        done
    done
    echo "missing:$missing"
    [ -z "$missing" ]
}

@test "skills: none is hidden by a paths: filter" {
    # Claude matches paths: with the files being worked on, not with the current
    # folder. '.claude/worktrees/**' made /iteration-complete, /phase-complete and
    # /pr-submit fail as unknown skills everywhere.
    local hidden
    hidden=$(grep -lE '^paths:[[:space:]]*$' .claude/skills/*/SKILL.md || true)
    echo "hidden: $hidden"
    [ -z "$hidden" ]
}

@test "skills: every dispatch type they send is one dispatch accepts" {
    local types bad
    types=$(sed -n 's/^VALID_TYPES="\(.*\)"/\1/p' agency/tools/dispatch)
    [ -n "$types" ]
    bad=$(grep -rhoE '^[[:space:]]*--type [a-z][a-z-]+ \\$' .claude/skills/iteration-complete .claude/skills/phase-complete \
        .claude/skills/pr-submit | awk '{print $2}' | sort -u | while read -r t; do
        [[ " $types " == *" $t "* ]] || echo "$t"
    done)
    echo "bad: $bad"
    [ -z "$bad" ]
}

@test "docs: every slash command they name exists" {
    local missing="" name file
    # Built into Claude Code
    local builtin=" compact exit loop clear feedback resume rename batch plugin mcp skill-creator "
    for file in CLAUDE.md agency/CLAUDE-*.md agency/templates/CLAUDE-*.md agency/templates/principal*/* \
        agency/hookify/*.md agency/hooks/*.sh agency/README/*.md agency/agents/*/agent.md .claude/skills/*/SKILL.md; do
        [ -f "$file" ] || continue
        for name in $(grep -oE '`/[a-z][a-z0-9-]*[` ]' "$file" | tr -d '`/ ' | sort -u); do
            [[ "$builtin" == *" $name "* ]] && continue
            [ -d ".claude/skills/$name" ] || [ -f ".claude/commands/$name.md" ] || missing="$missing $file:/$name"
        done
    done
    echo "missing:$missing"
    [ -z "$missing" ]
}
