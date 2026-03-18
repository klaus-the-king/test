#!/bin/bash
# setup_crons.sh — Install all cron jobs for the persistent memory system
# Run once: bash setup_crons.sh

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PYTHON=$(which python3)

echo "Setting up cron jobs..."
echo "Script directory: $SCRIPT_DIR"
echo "Python: $PYTHON"
echo ""

# Build cron entries
CRON_DECISIONS="0 8 * * * $SCRIPT_DIR/scripts/check_decisions.sh >> $SCRIPT_DIR/decisions_cron.log 2>&1"
CRON_INBOX="0 * * * * $PYTHON $SCRIPT_DIR/scripts/inbox_manager.py >> $SCRIPT_DIR/inbox_manager.log 2>&1"
CRON_TASKS="0 * * * * $PYTHON $SCRIPT_DIR/scripts/task_worker.py >> $SCRIPT_DIR/tasks.log 2>&1"

# Read existing crontab (ignore error if empty)
EXISTING=$(crontab -l 2>/dev/null || true)

# Add each entry if not already present
NEW_CRONS="$EXISTING"

if ! echo "$EXISTING" | grep -q "check_decisions.sh"; then
    NEW_CRONS="$NEW_CRONS
$CRON_DECISIONS"
    echo "[+] Added: Daily decision review check (08:00)"
else
    echo "[~] Already exists: check_decisions.sh"
fi

if ! echo "$EXISTING" | grep -q "inbox_manager.py"; then
    NEW_CRONS="$NEW_CRONS
$CRON_INBOX"
    echo "[+] Added: Hourly Gmail inbox manager"
else
    echo "[~] Already exists: inbox_manager.py"
fi

if ! echo "$EXISTING" | grep -q "task_worker.py"; then
    NEW_CRONS="$NEW_CRONS
$CRON_TASKS"
    echo "[+] Added: Hourly task worker"
else
    echo "[~] Already exists: task_worker.py"
fi

# Install updated crontab
echo "$NEW_CRONS" | crontab -

echo ""
echo "Cron jobs installed. Current crontab:"
crontab -l
echo ""
echo "Next steps:"
echo "  1. Gmail setup:  Place credentials.json in $SCRIPT_DIR/"
echo "                   pip install google-auth google-auth-oauthlib google-api-python-client anthropic flask"
echo "  2. Set API key:  export ANTHROPIC_API_KEY=your-key-here  (add to ~/.bashrc)"
echo "  3. Start dashboard: cd $SCRIPT_DIR/dashboard && python server.py"
echo "  4. Open browser: http://localhost:5000"
echo "  5. Test review:  $SCRIPT_DIR/review.sh"
