# Claude Persistent Memory System

## Session Start Protocol

At the beginning of EVERY session, read the following files in order:

1. `memory/user.md` — Who the user is, background, context
2. `memory/preferences.md` — Communication style, formatting, tooling preferences
3. `memory/people.md` — People the user has mentioned (colleagues, family, contacts)
4. `memory/decisions.md` — Recent decisions and ongoing context

After reading, briefly acknowledge what you remember (1-2 sentences max) so the user knows context was loaded.

## Session End Protocol

At the end of each session (or when the user says "goodbye", "that's all", "done for today"):

1. Update any of the memory files that changed during the session
2. Add new people mentioned to `memory/people.md`
3. Log any decisions described by the user to `decisions.csv` (format below)
4. Update `memory/user.md` with new personal context learned
5. Update `memory/preferences.md` if preferences were expressed

## Decision Logging

When the user describes a decision they are making, append to `decisions.csv`:
```
YYYY-MM-DD,"{decision}","{reasoning}","{expected outcome}",YYYY-MM-DD (30 days later),,
```

## Memory File Structure

### memory/user.md
Who the user is: name, role, projects, life context.

### memory/preferences.md
How the user likes things done: tone, format, tools, language, code style.

### memory/people.md
People the user mentions: name, relationship, context.

### memory/decisions.md
Summary of recent significant decisions for quick session context.

## Task System

- Tasks are stored in `tasks.json`
- The dashboard runs at `http://localhost:5000`
- Start the dashboard: `cd dashboard && python server.py`
- An hourly cron job (`scripts/task_worker.py`) processes tasks autonomously

## Decision Review System

- Decisions stored in `decisions.csv`
- Daily cron checks for overdue reviews (`scripts/check_decisions.sh`)
- Run `./review.sh` to see decisions marked "REVIEW DUE"

## Gmail Inbox Manager

- Hourly cron processes inbox (`scripts/inbox_manager.py`)
- Emails classified: URGENT / NEEDS_REPLY / FYI / TRASH
- Draft replies saved for URGENT and NEEDS_REPLY (never auto-sent)
- Status tracked in `emails_processed.json`, logs in `inbox_manager.log`
- Setup: `pip install google-auth google-auth-oauthlib google-api-python-client anthropic`
- Add Gmail OAuth credentials to `credentials.json`
