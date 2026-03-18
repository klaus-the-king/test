#!/bin/bash
# review.sh — Display decisions marked as "REVIEW DUE"

DECISIONS_FILE="$(dirname "$0")/decisions.csv"

if [ ! -f "$DECISIONS_FILE" ]; then
    echo "ERROR: decisions.csv not found at $DECISIONS_FILE"
    exit 1
fi

# Count matches (skip header)
COUNT=$(tail -n +2 "$DECISIONS_FILE" | grep -c "REVIEW DUE" 2>/dev/null || echo 0)

echo "=============================================="
echo "  DECISION REVIEW DASHBOARD"
echo "  $(date '+%Y-%m-%d %H:%M:%S')"
echo "=============================================="
echo ""

if [ "$COUNT" -eq 0 ]; then
    echo "  No decisions pending review."
    echo ""
    echo "  All decisions are up to date."
else
    echo "  $COUNT decision(s) pending review:"
    echo ""
    printf "  %-12s %-35s %-20s %-15s\n" "DATE" "DECISION" "EXPECTED OUTCOME" "REVIEW DATE"
    printf "  %-12s %-35s %-20s %-15s\n" "------------" "-----------------------------------" "--------------------" "---------------"
    echo ""

    # Parse CSV (skip header), filter REVIEW DUE
    tail -n +2 "$DECISIONS_FILE" | while IFS=',' read -r date decision reasoning expected_outcome review_date status label; do
        # Remove surrounding quotes
        label=$(echo "$label" | tr -d '"' | tr -d '\r')
        if [ "$label" = "REVIEW DUE" ]; then
            date=$(echo "$date" | tr -d '"')
            decision=$(echo "$decision" | tr -d '"' | cut -c1-34)
            expected_outcome=$(echo "$expected_outcome" | tr -d '"' | cut -c1-19)
            review_date=$(echo "$review_date" | tr -d '"')
            printf "  %-12s %-35s %-20s %-15s\n" "$date" "$decision" "$expected_outcome" "$review_date"
            echo ""
            echo "  Reasoning: $(echo "$reasoning" | tr -d '"')"
            echo "  ──────────────────────────────────────────"
        fi
    done
fi

echo ""
echo "  Full log: $DECISIONS_FILE"
echo "=============================================="
