#!/usr/bin/env python3
"""
inbox_manager.py — Hourly Gmail inbox classifier and draft responder.

Cron: 0 * * * * /usr/bin/python3 /home/user/test/scripts/inbox_manager.py >> /home/user/test/inbox_manager.log 2>&1

Setup:
    pip install google-auth google-auth-oauthlib google-api-python-client anthropic
    Place OAuth credentials in /home/user/test/credentials.json
    On first run, authenticate via browser (token saved to /home/user/test/token.json)
"""

import os
import sys
import json
import logging
import base64
import re
from datetime import datetime, timezone
from pathlib import Path
from email.mime.text import MIMEText

# ── Paths ──────────────────────────────────────────────────────────────────────
BASE_DIR = Path(__file__).resolve().parent.parent
CREDENTIALS_FILE = BASE_DIR / "credentials.json"
TOKEN_FILE = BASE_DIR / "token.json"
PROCESSED_FILE = BASE_DIR / "emails_processed.json"
LOG_FILE = BASE_DIR / "inbox_manager.log"

# ── Logging ────────────────────────────────────────────────────────────────────
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[
        logging.FileHandler(LOG_FILE),
        logging.StreamHandler(sys.stdout),
    ],
)
log = logging.getLogger(__name__)

# ── Gmail OAuth Scopes ─────────────────────────────────────────────────────────
SCOPES = [
    "https://www.googleapis.com/auth/gmail.readonly",
    "https://www.googleapis.com/auth/gmail.labels",
    "https://www.googleapis.com/auth/gmail.compose",
    "https://www.googleapis.com/auth/gmail.modify",
]

# ── Categories ─────────────────────────────────────────────────────────────────
CATEGORIES = ["URGENT", "NEEDS_REPLY", "FYI", "TRASH"]

CATEGORY_KEYWORDS = {
    "URGENT": [
        "urgent", "asap", "immediately", "critical", "emergency",
        "deadline today", "action required", "urgente", "imediato", "crítico",
        "prazo hoje", "ação necessária",
    ],
    "NEEDS_REPLY": [
        "please reply", "waiting for", "can you", "could you", "would you",
        "let me know", "your thoughts", "responda", "aguardando", "pode me",
        "poderia", "me informe",
    ],
    "TRASH": [
        "unsubscribe", "newsletter", "promo", "offer", "sale", "discount",
        "no-reply", "noreply", "marketing", "promoção", "desconto", "oferta",
    ],
}


def get_gmail_service():
    """Authenticate and return Gmail API service."""
    try:
        from google.oauth2.credentials import Credentials
        from google_auth_oauthlib.flow import InstalledAppFlow
        from google.auth.transport.requests import Request
        from googleapiclient.discovery import build
    except ImportError:
        log.error("Missing dependencies. Run: pip install google-auth google-auth-oauthlib google-api-python-client")
        sys.exit(1)

    creds = None
    if TOKEN_FILE.exists():
        creds = Credentials.from_authorized_user_file(str(TOKEN_FILE), SCOPES)

    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
        else:
            if not CREDENTIALS_FILE.exists():
                log.error(f"credentials.json not found at {CREDENTIALS_FILE}")
                log.error("Download OAuth credentials from Google Cloud Console")
                sys.exit(1)
            flow = InstalledAppFlow.from_client_secrets_file(str(CREDENTIALS_FILE), SCOPES)
            creds = flow.run_local_server(port=0)
        with open(TOKEN_FILE, "w") as f:
            f.write(creds.to_json())

    return build("gmail", "v1", credentials=creds)


def get_anthropic_client():
    """Return Anthropic client."""
    try:
        import anthropic
    except ImportError:
        log.error("Missing anthropic. Run: pip install anthropic")
        return None
    api_key = os.environ.get("ANTHROPIC_API_KEY")
    if not api_key:
        log.warning("ANTHROPIC_API_KEY not set — draft generation disabled")
        return None
    return anthropic.Anthropic(api_key=api_key)


def load_processed() -> dict:
    if PROCESSED_FILE.exists():
        with open(PROCESSED_FILE) as f:
            return json.load(f)
    return {"processed_ids": [], "last_run": None, "stats": {}}


def save_processed(data: dict):
    with open(PROCESSED_FILE, "w") as f:
        json.dump(data, f, indent=2, default=str)


def decode_body(payload) -> str:
    """Recursively extract plain text from email payload."""
    if payload.get("mimeType") == "text/plain":
        data = payload.get("body", {}).get("data", "")
        if data:
            return base64.urlsafe_b64decode(data + "==").decode("utf-8", errors="replace")
    if "parts" in payload:
        for part in payload["parts"]:
            text = decode_body(part)
            if text:
                return text
    return ""


def get_header(headers: list, name: str) -> str:
    for h in headers:
        if h["name"].lower() == name.lower():
            return h["value"]
    return ""


def classify_email(subject: str, snippet: str, sender: str) -> str:
    """Rule-based classification."""
    text = f"{subject} {snippet} {sender}".lower()
    for cat in ["URGENT", "TRASH", "NEEDS_REPLY"]:
        for kw in CATEGORY_KEYWORDS[cat]:
            if kw.lower() in text:
                return cat
    return "FYI"


def ensure_label(service, label_name: str) -> str:
    """Get or create a Gmail label, return its ID."""
    labels = service.users().labels().list(userId="me").execute().get("labels", [])
    for lbl in labels:
        if lbl["name"] == label_name:
            return lbl["id"]
    created = service.users().labels().create(
        userId="me",
        body={"name": label_name, "labelListVisibility": "labelShow", "messageListVisibility": "show"},
    ).execute()
    log.info(f"Created Gmail label: {label_name}")
    return created["id"]


def get_sent_emails(service, max_results: int = 20) -> list[dict]:
    """Fetch last N sent emails for tone analysis."""
    msgs = (
        service.users()
        .messages()
        .list(userId="me", labelIds=["SENT"], maxResults=max_results)
        .execute()
        .get("messages", [])
    )
    sent = []
    for m in msgs:
        msg = service.users().messages().get(userId="me", id=m["id"], format="full").execute()
        payload = msg.get("payload", {})
        headers = payload.get("headers", [])
        body = decode_body(payload)
        sent.append({
            "subject": get_header(headers, "Subject"),
            "to": get_header(headers, "To"),
            "body": body[:500],
        })
    return sent


def generate_draft_reply(client, original: dict, sent_samples: list[dict]) -> str:
    """Use Claude to generate a contextual draft reply."""
    if not client:
        return "[Draft generation disabled — ANTHROPIC_API_KEY not set]"

    samples_text = "\n\n".join(
        f"Subject: {s['subject']}\nTo: {s['to']}\nBody: {s['body']}" for s in sent_samples[:5]
    )
    prompt = f"""You are helping draft a reply to an email. Analyze the writing style from these sent email samples and match the tone exactly.

SENT EMAIL SAMPLES (for tone matching):
{samples_text}

EMAIL TO REPLY TO:
From: {original['sender']}
Subject: {original['subject']}
Body:
{original['body'][:1000]}

Write ONLY the reply body text (no subject line, no "Dear X" unless the samples use it).
Match the exact tone, formality level, and language (Portuguese or English) of the samples.
Keep it concise and professional."""

    try:
        import anthropic
        response = client.messages.create(
            model="claude-sonnet-4-6",
            max_tokens=500,
            messages=[{"role": "user", "content": prompt}],
        )
        return response.content[0].text
    except Exception as e:
        log.error(f"Draft generation failed: {e}")
        return f"[Draft generation failed: {e}]"


def create_gmail_draft(service, to: str, subject: str, body: str, thread_id: str = None):
    """Save a draft reply in Gmail."""
    message = MIMEText(body)
    message["to"] = to
    message["subject"] = f"Re: {subject}" if not subject.startswith("Re:") else subject
    raw = base64.urlsafe_b64encode(message.as_bytes()).decode()
    draft_body = {"message": {"raw": raw}}
    if thread_id:
        draft_body["message"]["threadId"] = thread_id
    service.users().drafts().create(userId="me", body=draft_body).execute()
    log.info(f"Draft saved for: {subject[:50]}")


def process_inbox():
    log.info("=== inbox_manager.py started ===")
    state = load_processed()
    already_processed = set(state.get("processed_ids", []))

    service = get_gmail_service()
    anthropic_client = get_anthropic_client()

    # Ensure category labels exist
    label_ids = {cat: ensure_label(service, f"AI/{cat}") for cat in CATEGORIES}

    # Fetch unread inbox messages
    results = (
        service.users()
        .messages()
        .list(userId="me", labelIds=["INBOX", "UNREAD"], maxResults=50)
        .execute()
    )
    messages = results.get("messages", [])
    log.info(f"Found {len(messages)} unread messages")

    if not messages:
        log.info("No new messages to process")
        state["last_run"] = datetime.now(timezone.utc).isoformat()
        save_processed(state)
        return

    # Load sent samples once
    sent_samples = get_sent_emails(service, max_results=20)
    log.info(f"Loaded {len(sent_samples)} sent emails for tone analysis")

    stats = {"URGENT": 0, "NEEDS_REPLY": 0, "FYI": 0, "TRASH": 0, "skipped": 0}

    for m in messages:
        msg_id = m["id"]
        if msg_id in already_processed:
            stats["skipped"] += 1
            continue

        try:
            msg = service.users().messages().get(userId="me", id=msg_id, format="full").execute()
            payload = msg.get("payload", {})
            headers = payload.get("headers", [])
            subject = get_header(headers, "Subject")
            sender = get_header(headers, "From")
            snippet = msg.get("snippet", "")
            body = decode_body(payload)
            thread_id = msg.get("threadId")

            category = classify_email(subject, snippet, sender)
            stats[category] += 1

            # Apply Gmail label
            service.users().messages().modify(
                userId="me",
                id=msg_id,
                body={"addLabelIds": [label_ids[category]]},
            ).execute()

            log.info(f"[{category}] {sender[:30]} | {subject[:50]}")

            # Generate draft for actionable emails
            if category in ("URGENT", "NEEDS_REPLY"):
                draft_body = generate_draft_reply(
                    anthropic_client,
                    {"sender": sender, "subject": subject, "body": body},
                    sent_samples,
                )
                create_gmail_draft(service, sender, subject, draft_body, thread_id)

            already_processed.add(msg_id)

        except Exception as e:
            log.error(f"Error processing message {msg_id}: {e}")

    state["processed_ids"] = list(already_processed)
    state["last_run"] = datetime.now(timezone.utc).isoformat()
    state["stats"] = {
        "last_run": stats,
        "totals": {
            k: state.get("stats", {}).get("totals", {}).get(k, 0) + stats.get(k, 0)
            for k in CATEGORIES
        },
    }
    save_processed(state)

    log.info(
        f"Done. URGENT={stats['URGENT']} NEEDS_REPLY={stats['NEEDS_REPLY']} "
        f"FYI={stats['FYI']} TRASH={stats['TRASH']} skipped={stats['skipped']}"
    )


if __name__ == "__main__":
    process_inbox()
