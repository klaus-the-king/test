#!/bin/bash
# check_decisions.sh — Daily cron job: mark decisions that have reached their review date
# Cron: 0 8 * * * /home/user/test/scripts/check_decisions.sh >> /home/user/test/decisions_cron.log 2>&1

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DECISIONS_FILE="$SCRIPT_DIR/../decisions.csv"
LOG_PREFIX="[$(date '+%Y-%m-%d %H:%M:%S')]"
TODAY=$(date '+%Y-%m-%d')

echo "$LOG_PREFIX check_decisions.sh started"

if [ ! -f "$DECISIONS_FILE" ]; then
    echo "$LOG_PREFIX ERROR: decisions.csv not found"
    exit 1
fi

# Read header
HEADER=$(head -n 1 "$DECISIONS_FILE")

# Process rows
TMPFILE=$(mktemp)
echo "$HEADER" > "$TMPFILE"

MARKED=0
while IFS=',' read -r date decision reasoning expected_outcome review_date status label; do
    review_date_clean=$(echo "$review_date" | tr -d '"' | tr -d '\r' | xargs)
    label_clean=$(echo "$label" | tr -d '"' | tr -d '\r' | xargs)
    status_clean=$(echo "$status" | tr -d '"' | tr -d '\r' | xargs)

    # Skip header (already written)
    if [ "$date" = "date" ]; then
        continue
    fi

    # Check if review date has been reached and not already marked
    if [ -n "$review_date_clean" ] && [ "$review_date_clean" \<= "$TODAY" ] && [ "$label_clean" != "REVIEW DUE" ]; then
        label='"REVIEW DUE"'
        MARKED=$((MARKED + 1))
        echo "$LOG_PREFIX Marked for review: $decision (review date: $review_date_clean)"
    fi

    echo "$date,$decision,$reasoning,$expected_outcome,$review_date,$status,$label" >> "$TMPFILE"
done < <(tail -n +2 "$DECISIONS_FILE")

# Replace original file
mv "$TMPFILE" "$DECISIONS_FILE"

echo "$LOG_PREFIX Done. $MARKED decision(s) newly marked as REVIEW DUE."
