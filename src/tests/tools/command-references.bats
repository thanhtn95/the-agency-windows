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
