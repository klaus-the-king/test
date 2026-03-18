// Task Dashboard — Frontend

const API = '';
let currentFilter = 'all';

// ── Init ───────────────────────────────────────────────────────────────────────
document.addEventListener('DOMContentLoaded', () => {
  loadStats();
  loadTasks();
  loadLog();

  document.getElementById('add-form').addEventListener('submit', handleAddTask);

  document.querySelectorAll('.filter-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      document.querySelectorAll('.filter-btn').forEach(b => b.classList.remove('active'));
      btn.classList.add('active');
      currentFilter = btn.dataset.filter;
      loadTasks();
    });
  });

  // Auto-refresh every 30s
  setInterval(() => { loadStats(); loadTasks(); loadLog(); }, 30000);
});

// ── API Helpers ────────────────────────────────────────────────────────────────
async function apiFetch(path, options = {}) {
  const res = await fetch(API + path, {
    headers: { 'Content-Type': 'application/json' },
    ...options,
  });
  if (!res.ok) {
    const err = await res.json().catch(() => ({ error: res.statusText }));
    throw new Error(err.error || 'Request failed');
  }
  return res.json();
}

// ── Stats ──────────────────────────────────────────────────────────────────────
async function loadStats() {
  try {
    const s = await apiFetch('/api/stats');
    document.getElementById('stat-pending').textContent = s.pending;
    document.getElementById('stat-high').textContent = s.high;
    document.getElementById('stat-medium').textContent = s.medium;
    document.getElementById('stat-low').textContent = s.low;
    document.getElementById('stat-done').textContent = s.done;
  } catch (e) {
    console.error('Stats error:', e);
  }
}

// ── Task List ──────────────────────────────────────────────────────────────────
async function loadTasks() {
  const list = document.getElementById('task-list');
  try {
    const url = currentFilter === 'all' ? '/api/tasks' : `/api/tasks?status=${currentFilter}`;
    const tasks = await apiFetch(url);
    if (tasks.length === 0) {
      list.innerHTML = '<div class="empty">No tasks found. Add one to get started.</div>';
      return;
    }
    list.innerHTML = tasks.map(renderTask).join('');
  } catch (e) {
    list.innerHTML = `<div class="empty">Error loading tasks: ${e.message}</div>`;
  }
}

function renderTask(t) {
  const priority = t.priority || 'MEDIUM';
  const status = t.status || 'pending';
  const created = t.created_at ? new Date(t.created_at).toLocaleDateString('pt-BR') : '';
  const completed = t.completed_at ? new Date(t.completed_at).toLocaleDateString('pt-BR') : null;
  const isDone = status === 'done';

  return `
    <div class="task-card ${isDone ? 'done' : ''}" data-id="${t.id}">
      <div class="priority-badge priority-${priority}"></div>
      <div class="task-body">
        <div class="task-title">${escHtml(t.title)}</div>
        ${t.description ? `<div class="task-desc">${escHtml(t.description)}</div>` : ''}
        <div class="task-meta">
          <span class="badge badge-${priority.toLowerCase()}">${priority}</span>
          <span class="badge badge-${status}">${status === 'done' ? 'Done' : 'Pending'}</span>
          <span class="task-date">${completed ? 'Completed ' + completed : 'Created ' + created}</span>
        </div>
      </div>
      <div class="task-actions">
        ${t.result ? `<button class="icon-btn" title="View result" onclick="showResult('${t.id}')">📋</button>` : ''}
        ${!isDone ? `<button class="icon-btn" title="Mark complete" onclick="completeTask('${t.id}')">✓</button>` : ''}
        <button class="icon-btn" title="Edit" onclick="openEdit(${JSON.stringify(t).replace(/"/g, '&quot;')})">✎</button>
        <button class="icon-btn danger" title="Delete" onclick="deleteTask('${t.id}')">✕</button>
      </div>
    </div>
  `;
}

// ── Add Task ───────────────────────────────────────────────────────────────────
async function handleAddTask(e) {
  e.preventDefault();
  const btn = e.target.querySelector('button[type=submit]');
  btn.disabled = true;
  btn.textContent = 'Adding...';

  try {
    await apiFetch('/api/tasks', {
      method: 'POST',
      body: JSON.stringify({
        title: document.getElementById('title').value.trim(),
        description: document.getElementById('description').value.trim(),
        priority: document.getElementById('priority').value,
      }),
    });
    e.target.reset();
    document.getElementById('priority').value = 'MEDIUM';
    await Promise.all([loadTasks(), loadStats(), loadLog()]);
  } catch (err) {
    alert('Error adding task: ' + err.message);
  } finally {
    btn.disabled = false;
    btn.textContent = 'Add Task';
  }
}

// ── Delete Task ────────────────────────────────────────────────────────────────
async function deleteTask(id) {
  if (!confirm('Delete this task?')) return;
  try {
    await apiFetch(`/api/tasks/${id}`, { method: 'DELETE' });
    await Promise.all([loadTasks(), loadStats(), loadLog()]);
  } catch (e) {
    alert('Error deleting task: ' + e.message);
  }
}

// ── Complete Task ──────────────────────────────────────────────────────────────
async function completeTask(id) {
  try {
    await apiFetch(`/api/tasks/${id}/complete`, { method: 'POST' });
    await Promise.all([loadTasks(), loadStats(), loadLog()]);
  } catch (e) {
    alert('Error completing task: ' + e.message);
  }
}

// ── Edit Modal ─────────────────────────────────────────────────────────────────
function openEdit(task) {
  document.getElementById('edit-id').value = task.id;
  document.getElementById('edit-title').value = task.title;
  document.getElementById('edit-description').value = task.description || '';
  document.getElementById('edit-priority').value = task.priority || 'MEDIUM';
  document.getElementById('edit-status').value = task.status || 'pending';
  document.getElementById('modal-overlay').style.display = 'flex';
}

async function saveEdit() {
  const id = document.getElementById('edit-id').value;
  try {
    await apiFetch(`/api/tasks/${id}`, {
      method: 'PUT',
      body: JSON.stringify({
        title: document.getElementById('edit-title').value.trim(),
        description: document.getElementById('edit-description').value.trim(),
        priority: document.getElementById('edit-priority').value,
        status: document.getElementById('edit-status').value,
      }),
    });
    closeModal();
    await Promise.all([loadTasks(), loadStats(), loadLog()]);
  } catch (e) {
    alert('Error saving: ' + e.message);
  }
}

function closeModal() {
  document.getElementById('modal-overlay').style.display = 'none';
}

// ── Result Modal ───────────────────────────────────────────────────────────────
let _taskCache = {};

async function showResult(id) {
  try {
    const tasks = await apiFetch('/api/tasks');
    const task = tasks.find(t => t.id === id);
    if (!task) return;
    document.getElementById('result-content').textContent = task.result || 'No result recorded.';
    document.getElementById('result-overlay').style.display = 'flex';
  } catch (e) {
    alert('Error loading result: ' + e.message);
  }
}

function closeResult() {
  document.getElementById('result-overlay').style.display = 'none';
}

// Close modals on overlay click
document.addEventListener('click', e => {
  if (e.target.id === 'modal-overlay') closeModal();
  if (e.target.id === 'result-overlay') closeResult();
});

// ── Log ────────────────────────────────────────────────────────────────────────
async function loadLog() {
  const el = document.getElementById('log-content');
  try {
    const data = await apiFetch('/api/log');
    if (!data.lines || data.lines.length === 0) {
      el.innerHTML = '<div class="log-line">No log entries yet.</div>';
      return;
    }
    // Show newest last, highlight keywords
    el.innerHTML = data.lines.slice(-50).map(line => {
      let cls = 'log-line';
      if (line.includes('URGENT') || line.includes('ERROR')) cls += ' urgent';
      if (line.includes('completed') || line.includes('Done')) cls += ' done';
      return `<div class="${cls}">${escHtml(line)}</div>`;
    }).join('');
    el.scrollTop = el.scrollHeight;
  } catch (e) {
    el.innerHTML = `<div class="log-line">Could not load log: ${e.message}</div>`;
  }
}

// ── Utils ──────────────────────────────────────────────────────────────────────
function escHtml(str) {
  return String(str)
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}
