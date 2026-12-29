#!/usr/bin/env python3
"""
TaskCompleted hook - captures plan artifacts when a planning session completes.

When permission_mode is "plan", this hook:
1. Reads the plan content from the transcript
2. Detects any REQUEST-xxx references that drove the planning
3. Saves the plan as agency/workstreams/{workstream}/plan-{workstream}-{slug}-{date}.md
4. Feeds back the saved path to Claude

Input (stdin): JSON with session_id, transcript_path, permission_mode, task_subject, etc.
Exit codes:
  0 - Success (stdout shown to Claude as feedback)
  2 - Block (stderr shown to Claude as error)
"""

import json
import os
import re
import shutil
import subprocess
import sys
import time
from datetime import date
from pathlib import Path


def slugify(text: str) -> str:
    """Convert text to a URL-friendly slug."""
    text = text.lower().strip()
    text = re.sub(r'[^\w\s-]', '', text)
    text = re.sub(r'[-\s]+', '-', text)
    return text[:50].rstrip('-')


def extract_request_ids(text: str) -> list[str]:
    """Extract REQUEST-xxx-NNNN identifiers from text."""
    return list(set(re.findall(r'REQUEST-\w+-\d{4}', text)))


def extract_from_transcript(transcript_path: str) -> dict:
    """
    Extract plan content, prompt context, and request references from transcript.
    Returns dict with keys: plan_content, prompt_context, request_ids.
    """
    result = {
        "plan_content": "",
        "prompt_context": "",
        "request_ids": [],
    }

    try:
        with open(transcript_path, 'r', encoding='utf-8') as f:
            lines = f.readlines()

        user_prompts = []
        plan_file_content = None
        all_text = []  # Accumulate all text for REQUEST scanning

        for line in lines:
            line = line.strip()
            if not line:
                continue
            try:
                entry = json.loads(line)
            except json.JSONDecodeError:
                continue
            if not isinstance(entry, dict) or entry.get("isMeta"):
                continue
            # Claude Code nests role and content under "message"
            if isinstance(entry.get("message"), dict):
                entry = entry["message"]

            # Collect user messages as prompt context
            if entry.get("role") == "user":
                content = entry.get("content", "")
                if isinstance(content, str) and content.strip():
                    all_text.append(content)
                    if not content.startswith("<system-reminder>"):
                        user_prompts.append(content.strip())
                elif isinstance(content, list):
                    for block in content:
                        if isinstance(block, dict) and block.get("type") == "text":
                            text = block.get("text", "").strip()
                            all_text.append(text)
                            if text and not text.startswith("<system-reminder>"):
                                user_prompts.append(text)

            # Collect assistant text for REQUEST scanning + plan file detection
            if entry.get("role") == "assistant":
                content = entry.get("content", [])
                if isinstance(content, str):
                    all_text.append(content)
                elif isinstance(content, list):
                    for block in content:
                        if isinstance(block, dict):
                            if block.get("type") == "text":
                                all_text.append(block.get("text", ""))
                            elif block.get("type") == "tool_use":
                                tool_input = block.get("input", {})
                                if block.get("name") == "ExitPlanMode" and tool_input.get("plan"):
                                    plan_file_content = tool_input["plan"]
                                # Check for Write to plan file
                                if block.get("name") == "Write":
                                    file_path = tool_input.get("file_path", "")
                                    if "/plans/" in file_path or "plan" in file_path.lower():
                                        plan_file_content = tool_input.get("content", "")

        # Build prompt context from first few user prompts
        if user_prompts:
            result["prompt_context"] = user_prompts[0]
            if len(user_prompts) > 1:
                for p in user_prompts[1:4]:
                    if len(p) < 500:
                        result["prompt_context"] += f"\n> {p}"

        # Use plan file if agent already wrote one
        if plan_file_content:
            result["plan_content"] = plan_file_content

        # Scan all text for REQUEST references
        combined = "\n".join(all_text)
        result["request_ids"] = extract_request_ids(combined)

    except Exception as e:
        sys.stderr.write(f"Warning: Could not parse transcript: {e}\n")

    return result


def _resolve_workstream(project_dir: str) -> str:
    """Pick the workstream the plan belongs to: one that exists, else "agency"."""
    candidates = []
    try:
        branch = subprocess.check_output(
            ["git", "branch", "--show-current"],
            cwd=project_dir, text=True, stderr=subprocess.DEVNULL
        ).strip()
        candidates.append(branch.split("/")[-1])
    except (OSError, subprocess.CalledProcessError):
        pass
    candidates.append(Path(project_dir).name)

    workstreams = Path(project_dir) / "agency" / "workstreams"
    for name in candidates:
        if name and (workstreams / name).is_dir():
            return name
    return "agency"


def _resolve_identity(project_dir: str) -> tuple[str, str]:
    """Return (principal, agent address) from the framework's agent-identity tool."""
    bash = shutil.which("bash")
    tool = Path(project_dir) / "agency" / "tools" / "agent-identity"
    if bash and tool.is_file():
        try:
            output = subprocess.check_output(
                [bash, tool.as_posix(), "--json"],
                cwd=project_dir, text=True, encoding="utf-8",
                stderr=subprocess.DEVNULL, timeout=8
            )
            who = json.loads(output)
            return who["principal"], f'{who["repo"]}/{who["principal"]}/{who["agent"]}'
        except (OSError, subprocess.SubprocessError, ValueError, KeyError):
            pass
    return "unknown", "unknown"


def main():
    # Hook input and output are UTF-8; Windows would use the system code page
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")

    try:
        hook_input = json.loads(sys.stdin.read())
    except json.JSONDecodeError:
        sys.exit(0)

    permission_mode = hook_input.get("permission_mode", "")
    task_subject = hook_input.get("task_subject", "")
    task_description = hook_input.get("task_description", "")
    transcript_path = hook_input.get("transcript_path", "")
    cwd = hook_input.get("cwd", os.getcwd())

    # Only act on plan mode completions
    if permission_mode != "plan":
        sys.exit(0)

    project_dir = os.environ.get("CLAUDE_PROJECT_DIR", cwd)

    # D42-R7: resolve workstream for plan placement
    # Try: branch name → repo folder name → default to the "agency" workstream
    workstream = _resolve_workstream(project_dir)

    # D42-R7: write to agency/workstreams/{W}/ root (per content split spec)
    plans_dir = Path(project_dir) / "agency" / "workstreams" / workstream
    plans_dir.mkdir(parents=True, exist_ok=True)
    history_dir = plans_dir / "history"
    history_dir.mkdir(parents=True, exist_ok=True)

    # Check if a plan was already captured recently (agent did it manually)
    recent_plans = []
    for f in plans_dir.glob("plan-*.md"):
        if time.time() - f.stat().st_mtime < 120:
            recent_plans.append(f.name)

    if recent_plans:
        print(f"Plan already captured as {recent_plans[-1]}")
        sys.exit(0)

    # Extract from transcript
    extracted = extract_from_transcript(transcript_path)

    if not extracted["plan_content"] and not task_subject:
        sys.exit(0)

    # Collect REQUEST references from all sources
    request_ids = set(extracted["request_ids"])

    # Also check task subject/description for REQUEST references
    if task_subject:
        request_ids.update(extract_request_ids(task_subject))
    if task_description:
        request_ids.update(extract_request_ids(task_description))

    # Format the Related field
    request_ids_sorted = sorted(request_ids)
    if request_ids_sorted:
        related_field = ", ".join(request_ids_sorted)
    else:
        related_field = "N/A"

    # D42-R7: new naming convention per workstream content split spec
    # plan-{W}-{slug}-{YYYYMMDD}.md at workstream root
    slug = slugify(task_subject) if task_subject else "untitled"
    today = date.today().isoformat()
    today_compact = date.today().strftime("%Y%m%d")
    filename = f"plan-{workstream}-{slug}-{today_compact}.md"

    # Archive existing plan with same name if present (superseded → history/)
    existing_plan = plans_dir / filename
    if existing_plan.exists():
        now_hhmm = time.strftime("%H%M")
        archive_name = f"plan-{workstream}-{slug}-{today_compact}-{now_hhmm}.md"
        existing_plan.rename(history_dir / archive_name)
        sys.stderr.write(f"plan-capture: archived superseded plan → history/{archive_name}\n")

    principal, agent = _resolve_identity(project_dir)

    # Build the plan file with frontmatter per content split spec
    if extracted["plan_content"] and extracted["plan_content"].startswith("# "):
        # Plan was already formatted by the agent — use as-is with frontmatter
        artifact_content = f"""---
type: plan
workstream: {workstream}
principal: {principal}
agent: {agent}
date: {today}
slug: {slug}
---

{extracted["plan_content"]}
"""
    else:
        prompt_section = (
            f"> {extracted['prompt_context']}"
            if extracted["prompt_context"]
            else "> (captured from plan mode session)"
        )

        artifact_content = f"""---
type: plan
workstream: {workstream}
principal: {principal}
agent: {agent}
date: {today}
slug: {slug}
---

# {task_subject or 'Untitled Plan'}

## Prompt Context
{prompt_section}

## Plan
{extracted["plan_content"] or '(Plan content not captured — check transcript)'}

## Outcome
(pending implementation)
"""

    plan_path = plans_dir / filename
    plan_path.write_text(artifact_content, encoding="utf-8", newline="\n")

    # Feed back to Claude
    print(f"plan-capture: saved → agency/workstreams/{workstream}/{filename}")
    sys.exit(0)


if __name__ == "__main__":
    main()
