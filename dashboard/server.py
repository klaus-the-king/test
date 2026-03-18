#!/usr/bin/env python3
"""
Task Dashboard Server — Flask API + serves static frontend.

Usage: python dashboard/server.py
Opens: http://localhost:5000
"""

import json
import uuid
from datetime import datetime, timezone
from pathlib import Path

try:
    from flask import Flask, request, jsonify, send_from_directory
except ImportError:
    print("Flask not installed. Run: pip install flask")
    raise

BASE_DIR = Path(__file__).resolve().parent.parent
TASKS_FILE = BASE_DIR / "tasks.json"
LOG_FILE = BASE_DIR / "tasks.log"
STATIC_DIR = Path(__file__).resolve().parent / "static"

app = Flask(__name__, static_folder=str(STATIC_DIR))

PRIORITY_ORDER = {"HIGH": 0, "MEDIUM": 1, "LOW": 2}


# ── Helpers ────────────────────────────────────────────────────────────────────

def load_tasks() -> list:
    if not TASKS_FILE.exists():
        return []
    with open(TASKS_FILE) as f:
        return json.load(f)


def save_tasks(tasks: list):
    with open(TASKS_FILE, "w") as f:
        json.dump(tasks, f, indent=2, default=str)


def append_log(msg: str):
    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    with open(LOG_FILE, "a") as f:
        f.write(f"[{ts}] [dashboard] {msg}\n")


# ── API Routes ─────────────────────────────────────────────────────────────────

@app.route("/api/tasks", methods=["GET"])
def get_tasks():
    tasks = load_tasks()
    status_filter = request.args.get("status")
    if status_filter:
        tasks = [t for t in tasks if t.get("status") == status_filter]
    tasks.sort(key=lambda t: (
        PRIORITY_ORDER.get(t.get("priority", "LOW"), 99),
        t.get("created_at", "")
    ))
    return jsonify(tasks)


@app.route("/api/tasks", methods=["POST"])
def create_task():
    data = request.get_json()
    if not data or not data.get("title"):
        return jsonify({"error": "title is required"}), 400

    task = {
        "id": str(uuid.uuid4())[:8],
        "title": data["title"].strip(),
        "description": data.get("description", ""),
        "priority": data.get("priority", "MEDIUM").upper(),
        "status": "pending",
        "created_at": datetime.now(timezone.utc).isoformat(),
        "completed_at": None,
        "result": None,
    }

    if task["priority"] not in PRIORITY_ORDER:
        return jsonify({"error": "priority must be HIGH, MEDIUM, or LOW"}), 400

    tasks = load_tasks()
    tasks.append(task)
    save_tasks(tasks)
    append_log(f"Task created: [{task['priority']}] {task['title']} (id={task['id']})")
    return jsonify(task), 201


@app.route("/api/tasks/<task_id>", methods=["PUT"])
def update_task(task_id):
    data = request.get_json()
    tasks = load_tasks()
    for task in tasks:
        if task.get("id") == task_id:
            for field in ("title", "description", "priority", "status"):
                if field in data:
                    task[field] = data[field]
            if data.get("priority"):
                task["priority"] = task["priority"].upper()
            save_tasks(tasks)
            append_log(f"Task updated: {task_id} — {data}")
            return jsonify(task)
    return jsonify({"error": "Task not found"}), 404


@app.route("/api/tasks/<task_id>", methods=["DELETE"])
def delete_task(task_id):
    tasks = load_tasks()
    original_len = len(tasks)
    tasks = [t for t in tasks if t.get("id") != task_id]
    if len(tasks) == original_len:
        return jsonify({"error": "Task not found"}), 404
    save_tasks(tasks)
    append_log(f"Task deleted: {task_id}")
    return jsonify({"deleted": task_id})


@app.route("/api/tasks/<task_id>/complete", methods=["POST"])
def complete_task(task_id):
    tasks = load_tasks()
    for task in tasks:
        if task.get("id") == task_id:
            task["status"] = "done"
            task["completed_at"] = datetime.now(timezone.utc).isoformat()
            save_tasks(tasks)
            append_log(f"Task manually completed: {task_id}")
            return jsonify(task)
    return jsonify({"error": "Task not found"}), 404


@app.route("/api/stats", methods=["GET"])
def get_stats():
    tasks = load_tasks()
    return jsonify({
        "total": len(tasks),
        "pending": sum(1 for t in tasks if t.get("status") == "pending"),
        "done": sum(1 for t in tasks if t.get("status") == "done"),
        "high": sum(1 for t in tasks if t.get("priority") == "HIGH" and t.get("status") != "done"),
        "medium": sum(1 for t in tasks if t.get("priority") == "MEDIUM" and t.get("status") != "done"),
        "low": sum(1 for t in tasks if t.get("priority") == "LOW" and t.get("status") != "done"),
    })


@app.route("/api/log", methods=["GET"])
def get_log():
    if not LOG_FILE.exists():
        return jsonify({"lines": []})
    with open(LOG_FILE) as f:
        lines = f.readlines()
    return jsonify({"lines": [l.rstrip() for l in lines[-100:]]})


# ── Static Frontend ────────────────────────────────────────────────────────────

@app.route("/", defaults={"path": ""})
@app.route("/<path:path>")
def serve_static(path):
    if path and (STATIC_DIR / path).exists():
        return send_from_directory(str(STATIC_DIR), path)
    return send_from_directory(str(STATIC_DIR), "index.html")


if __name__ == "__main__":
    print("Task Dashboard starting at http://localhost:5000")
    app.run(host="0.0.0.0", port=5000, debug=False)
