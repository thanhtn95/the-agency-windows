#!/bin/bash
#
# demo.sh - Guided demo of The Agency. Speaker notes: demo/DEMO.md
#
# Usage (Command Prompt, from the the-agency-windows folder):
#   demo\demo.cmd              the whole demo, one step per Enter
#   demo\demo.cmd --prepare    only create the demo project, before the audience arrives
#   demo\demo.cmd --no-captain stop before opening the captain (uses no Claude quota)
#
# Everything happens in a new folder next to this repo (agency-demo, agency-demo-2, ...).

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PARENT="$(dirname "$REPO")"
READY_FILE="$PARENT/.agency-demo-ready"
REQUEST="Build a small bill splitter in two separate parts: a web page, and a command line tool that runs with Node. Plain HTML and JavaScript, no packages to install. Both take the total, the tip percent and the number of people, and show what each person pays. The request is complete, so set up the agents you need and then ask me before starting them."

PREPARE=false
CAPTAIN=true
for arg in "$@"; do
    case "$arg" in
        --prepare) PREPARE=true ;;
        --no-captain) CAPTAIN=false ;;
        *) echo "Usage: demo\\demo.cmd [--prepare | --no-captain]"; [[ "$arg" == "--help" || "$arg" == "-h" ]] && exit 0; exit 1 ;;
    esac
done

BOLD=$'\033[1m' GREEN=$'\033[32m' RED=$'\033[31m' CYAN=$'\033[36m' NC=$'\033[0m'

title() { printf '\n%s\n%s%s%s\n%s\n\n' "------------------------------------------------------------" "$BOLD$CYAN" "$1" "$NC" "------------------------------------------------------------"; }
say() { printf '%s\n' "$1"; }
good() { printf '%s  OK  %s %s\n' "$GREEN" "$NC" "$1"; }
stopped() { printf '%s BLOCKED %s %s\n' "$RED" "$NC" "$1"; }
next() { printf '\n%sPress Enter to continue%s ' "$BOLD" "$NC"; read -r _ || true; echo; }
die() { printf '%s%s%s\n' "$RED" "$1" "$NC" >&2; exit 1; }

check_tools() {
    local tool missing=""
    for tool in git claude jq python3 node; do
        if command -v "$tool" > /dev/null 2>&1; then good "$tool"; else missing="$missing $tool"; fi
    done
    [[ -z "$missing" ]] || die "Missing:$missing. Run agency\\tools\\platform-setup, then open a new Command Prompt. Node comes from https://nodejs.org"
}

create_project() {
    local n=1 log
    PROJECT="$PARENT/agency-demo"
    while [[ -e "$PROJECT" ]]; do n=$((n + 1)); PROJECT="$PARENT/agency-demo-$n"; done
    log="$(mktemp)"
    say "Creating $(basename "$PROJECT") (about 20 seconds)..."
    if ! "$REPO/agency/tools/project-create" "$PROJECT" --no-launch > "$log" 2>&1; then
        tail -15 "$log" >&2
        die "Could not create the demo project. Full log: $log"
    fi
    rm -f "$log"
    good "Project ready: $(cygpath -w "$PROJECT" 2>/dev/null || echo "$PROJECT")"
}

# --- Step: safety rules -------------------------------------------------------
# Feeds commands to the same hook Claude Code calls before it runs anything.
try_command() {
    local answer
    answer="$(jq -n --arg c "$1" '{tool_name: "Bash", tool_input: {command: $c}}' | (cd "$PROJECT" && bash agency/hooks/block-raw-tools.sh 2>/dev/null) || true)"
    if [[ "$answer" == *'"block"'* ]]; then stopped "$1"; else good "$1"; fi
}

# --- Step: receipts -----------------------------------------------------------
gate_demo() {
    local dir="$PROJECT/.claude/worktrees/receipt-demo" hash base
    (cd "$PROJECT" && ./agency/tools/worktree-create receipt-demo) > /dev/null 2>&1 || die "Could not create the receipt example."
    cd "$dir"
    base="$(git rev-parse HEAD)"
    say "An agent writes some code:"
    say "    const price = (total, people) => total / people;"
    echo "const price = (total, people) => total / people;" > price.js
    hash="$(./agency/tools/diff-hash --base "$base" --working --json | jq -r .full_hash)"
    ./agency/tools/receipt-sign --type qgr --boundary iteration-complete --org demo --principal demo \
        --agent receipt-demo --workstream demo --project price --diff-base "$base" \
        --hash-a "$hash" --hash-b "$hash" --hash-c "$hash" --hash-d "$hash" --hash-e "$hash" > /dev/null
    git add -A 2> /dev/null
    git commit --quiet --no-verify -m "demo: price" > /dev/null 2>&1
    good "Receipt signed. Its fingerprint of the code: ${hash:0:7}"
    next
    say "Check the receipt against the code:"
    ./agency/tools/receipt-verify --latest > /dev/null 2>&1 || die "The receipt example did not verify."
    good "The code is exactly what was signed."
    next
    say "Now someone sneaks in a change after the review:"
    say "    const price = (total, people) => total / people + 1;"
    echo "const price = (total, people) => total / people + 1;" > price.js
    git add -A 2> /dev/null
    git commit --quiet --no-verify -m "demo: sneaky change" > /dev/null 2>&1
    if ./agency/tools/receipt-verify --latest > /dev/null 2>&1; then die "The sneaky change was not detected."; fi
    stopped "The code changed after the review. A pull request is refused."
    cd "$PROJECT"
    ./agency/tools/worktree-delete receipt-demo --force > /dev/null 2>&1 || true
    git branch -D receipt-demo > /dev/null 2>&1 || true
}

open_captain() {
    # Values go through the environment, so no shell re-reads them.
    DEMO_DIR="$(cygpath -w "$PROJECT")" DEMO_ARGS="/k title captain & claude --agent captain \"$REQUEST\"" \
        powershell.exe -NoProfile -NonInteractive -Command \
        'Start-Process -FilePath cmd.exe -WorkingDirectory $env:DEMO_DIR -ArgumentList $env:DEMO_ARGS -ErrorAction Stop'
}

# --- Run ----------------------------------------------------------------------

if [[ "$PREPARE" == "true" ]]; then
    title "Preparing the demo"
    check_tools
    create_project
    echo "$PROJECT" > "$READY_FILE"
    say ""
    say "Ready. Run demo\\demo.cmd when the audience is there."
    exit 0
fi

title "The Agency: a team of AI agents that builds software"
say "You talk to one agent, the captain. It splits the work, gives each part to"
say "its own agent, and checks the reviews before a pull request."
next

title "1. One command makes a project"
check_tools
PROJECT=""
if [[ -f "$READY_FILE" ]]; then
    PROJECT="$(cat "$READY_FILE")"
    rm -f "$READY_FILE"
fi
if [[ -n "$PROJECT" && -d "$PROJECT/agency" ]]; then
    good "Project ready: $(cygpath -w "$PROJECT" 2>/dev/null || echo "$PROJECT")"
else
    create_project
fi
say ""
say "It already contains:"
say "  $(ls -d "$PROJECT"/.claude/skills/*/ | wc -l | tr -d ' ') skills (ready-made ways of working, such as /quality-gate)"
say "  $(ls "$PROJECT"/agency/hookify/*.md | wc -l | tr -d ' ') safety rules"
say "  $(ls "$PROJECT"/.claude/agents/*/reviewer-*.md | wc -l | tr -d ' ') review agents and the captain"
next

title "2. Safety rules stop dangerous commands"
say "These commands go through the real check that runs before every command:"
say ""
try_command "git push --force"
try_command "gh pr merge 12"
try_command "./agency/tools/git-safe status"
next

title "3. Reviewed code gets a receipt"
say "After a review, the code gets a signed receipt. Here we sign an example"
say "without a real review, to show what happens when code changes afterwards."
say ""
gate_demo
next

if [[ "$CAPTAIN" != "true" ]]; then
    say "Stopped before the captain, as asked."
else
    title "4. Ask the captain to build something"
    say "The request:"
    say ""
    say "$REQUEST" | fold -s -w 76 | sed 's/^/  /'
    say ""
    say "The captain opens in a new window. Answer yes when it asks to start the agents."
    next
    if open_captain; then good "Captain started in a new window."; else
        say "Could not open a window. In a new Command Prompt, run:"
        say "  cd /d \"$(cygpath -w "$PROJECT")\""
        say "  claude --agent captain"
        say "and paste the request above."
    fi
fi

say ""
say "Demo project: $(cygpath -w "$PROJECT" 2>/dev/null || echo "$PROJECT")"
say "Close its windows and delete that folder when you no longer need it."
