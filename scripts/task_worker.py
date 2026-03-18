#!/usr/bin/env python3
"""
task_worker.py — Hourly autonomous task processor.

Cron: 0 * * * * /usr/bin/python3 /home/user/test/scripts/task_worker.py >> /home/user/test/tasks.log 2>&1

Reads tasks.json, picks the highest-priority incomplete task, works on it using Claude,
logs the result, and marks it complete.
"""

import json
import os
import sys
import subprocess
import tempfile
from datetime import datetime, timezone
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent
TASKS_FILE = BASE_DIR / "tasks.json"
LOG_FILE = BASE_DIR / "tasks.log"

PRIORITY_ORDER = {"HIGH": 0, "MEDIUM": 1, "LOW": 2}


def log(msg: str):
    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    line = f"[{ts}] {msg}"
    print(line, flush=True)
    with open(LOG_FILE, "a") as f:
        f.write(line + "\n")


def load_tasks() -> list:
    if not TASKS_FILE.exists():
        return []
    with open(TASKS_FILE) as f:
        return json.load(f)


def save_tasks(tasks: list):
    with open(TASKS_FILE, "w") as f:
        json.dump(tasks, f, indent=2, default=str)


def get_anthropic_client():
    try:
        import anthropic
    except ImportError:
        log("ERROR: anthropic not installed. Run: pip install anthropic")
        return None
    api_key = os.environ.get("ANTHROPIC_API_KEY")
    if not api_key:
        log("ERROR: ANTHROPIC_API_KEY not set")
        return None
    return anthropic.Anthropic(api_key=api_key)


def work_on_task(task: dict) -> str:
    """Use Claude to work on a task and return the result."""
    client = get_anthropic_client()
    if not client:
        return "Skipped — Anthropic client not available"

    import anthropic

    prompt = f"""You are an autonomous task assistant. Work on the following task and provide a detailed result.

Task: {task['title']}
Priority: {task['priority']}
Description: {task.get('description', 'No additional description')}
Created: {task.get('created_at', 'unknown')}

Provide:
1. What you did (or would do) to complete this task
2. The result or deliverable
3. Any files created or commands run
4. Next steps if the task is only partially complete

Be specific and actionable. If the task involves code, write the code."""

    try:
        response = client.messages.create(
            model="claude-sonnet-4-6",
            max_tokens=2000,
            messages=[{"role": "user", "content": prompt}],
        )
        return response.content[0].text
    except Exception as e:
        return f"Error calling Claude API: {e}"


def run():
    log("=== task_worker.py started ===")
    tasks = load_tasks()
    pending = [t for t in tasks if t.get("status") != "done"]

    if not pending:
        log("No pending tasks. Nothing to do.")
        return

    log(f"{len(pending)} pending task(s) found")

    # Sort by priority then creation date
    pending.sort(key=lambda t: (
        PRIORITY_ORDER.get(t.get("priority", "LOW"), 99),
        t.get("created_at", "")
    ))

    task = pending[0]
    log(f"Working on: [{task['priority']}] {task['title']} (id={task.get('id')})")

    result = work_on_task(task)

    log(f"Task completed: {task['title']}")
    log(f"Result preview: {result[:200]}...")

    # Update task in main list
    for t in tasks:
        if t.get("id") == task.get("id"):
            t["status"] = "done"
            t["completed_at"] = datetime.now(timezone.utc).isoformat()
            t["result"] = result
            break

    save_tasks(tasks)
    log(f"Task marked as done and result saved.")
    log("=== task_worker.py finished ===")


if __name__ == "__main__":
    run()
