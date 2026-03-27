# CYCLER API — Contract Reference

Base URL: `http://localhost:8000`
Auth: `Authorization: Bearer <token>` (all endpoints except auth)

---

## Auth

### POST /auth/register
Create account. Returns JWT immediately.

**Body**
```json
{
  "username": "pedrosilva",
  "email": "pedro@example.com",
  "password": "minimo8chars",
  "display_name": "Pedro"
}
```
**Response 201**
```json
{
  "access_token": "eyJ...",
  "token_type": "bearer",
  "user_id": "uuid",
  "username": "pedrosilva"
}
```
**Validations:** username 3-32 chars alphanumeric/underscore, email valid, password ≥8 chars, unique username+email.

---

### POST /auth/login
```json
{ "email": "pedro@example.com", "password": "minimo8chars" }
```
**Response 200** — same as register.

---

## Profile

### GET /profile/me
Returns current user stats.
```json
{
  "id": "uuid",
  "username": "pedrosilva",
  "display_name": "Pedro",
  "total_score": 1500,
  "tiles_captured": 12,
  "total_distance_m": 4320.5,
  "member_since": "2026-01-01T00:00:00Z",
  "rank": 42
}
```

---

## Activity

### POST /activity/start
Start a new GPS activity session.
```json
{ "start_lat": -23.55, "start_lng": -46.63, "client_app_version": "0.1.0", "device_os": "android" }
```
**Response 201**
```json
{ "id": "uuid", "status": "active", "started_at": "...", "score_earned": 0, "tiles_captured": 0, "is_flagged": false }
```
**Note:** Any existing active activity is auto-discarded.

---

### POST /activity/{id}/location
Batch upload of GPS points. Called every 15s or when batch reaches 30 points.
```json
{
  "points": [
    {
      "lat": -23.551,
      "lng": -46.632,
      "accuracy_m": 5.0,
      "speed_ms": 1.4,
      "heading_deg": 90.0,
      "altitude_m": 780.0,
      "recorded_at": "2026-01-01T12:00:00Z"
    }
  ]
}
```
**Response 200**
```json
{ "accepted": 1, "rejected": 0, "fraud_signals": [] }
```
**Validations:** max 500 points per batch, lat/lng ranges, activity must be active.

**Antifraude applied:** impossible_speed, gps_jump, teleport, low_accuracy.

---

### GET /activity/{id}/capturable
Get tiles the user can currently capture.
```json
{
  "tiles": [
    {
      "h3_index": "89283082837ffff",
      "center_lat": -23.551,
      "center_lng": -46.632,
      "dwell_seconds": 45,
      "is_eligible": true
    }
  ],
  "current_h3_index": "89283082837ffff"
}
```
**Note:** `is_eligible` = `dwell_seconds >= min_tile_dwell_seconds (30)`. Already-captured tiles are excluded.

---

### POST /activity/{id}/capture
Capture a tile.
```json
{ "h3_index": "89283082837ffff", "activity_id": "uuid" }
```
**Response 200**
```json
{
  "success": true,
  "h3_index": "89283082837ffff",
  "score_awarded": 115,
  "total_score": 1615,
  "message": "Tile captured! +115 pts"
}
```
**Antifraude applied:** no_dwell, duplicate_capture.

---

### POST /activity/{id}/stop
End session. Computes final stats.
```json
{ "end_lat": -23.560, "end_lng": -46.640 }
```
**Response 200**
```json
{
  "activity": { "id": "uuid", "status": "completed", "score_earned": 500, "tiles_captured": 4, ... },
  "score_earned": 500,
  "tiles_captured": 4,
  "distance_m": 2340.5,
  "duration_s": 1800,
  "is_flagged": false
}
```

---

### GET /activity/{id}
Get activity details. Works for any status.

---

## Leaderboard

### GET /leaderboard?period=all_time&limit=50
```json
{
  "period": "all_time",
  "entries": [
    { "rank": 1, "user_id": "uuid", "username": "top1", "display_name": "Top Player", "total_score": 9800, "tiles_captured": 87 }
  ],
  "my_rank": 42,
  "snapshot_at": "2026-01-01T12:00:00Z"
}
```
**Note:** Falls back to live query if no snapshot exists yet.

---

## Telemetry

### POST /telemetry/events
Fire-and-forget. Always returns 204.
```json
{
  "events": [
    {
      "event_type": "app_start",
      "payload": { "cold_start": true },
      "app_version": "0.1.0",
      "platform": "android",
      "occurred_at": "2026-01-01T12:00:00Z"
    }
  ]
}
```

---

## Score Model

| Event | Points |
|---|---|
| Tile capture (base) | 100 |
| Dwell bonus | +1/s above 30s minimum (max +60) |
| Total per tile max | 160 |

MVP doesn't include: first-ever capture bonus, streak bonuses, tile rarity. Those are post-MVP.

---

## Antifraude Signals

| Signal | Trigger | Severity |
|---|---|---|
| `impossible_speed` | Speed between consecutive points > 20 m/s | 0.3–1.0 |
| `gps_jump` | Distance > 500m in < 5s | 0.8 |
| `teleport` | Distance > 1000m in < 60s | 0.9 |
| `low_accuracy` | GPS accuracy > 100m | 0.3 |
| `no_dwell` | Capture attempt with < 30s dwell | 0.6 |
| `duplicate_capture` | Same tile captured twice in same activity | 0.7 |

**Fraud score:** weighted aggregate. ≥0.6 → activity flagged. ≥0.9 → captures auto-invalidated.
