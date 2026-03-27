# CYCLER — MVP

Geographic gamification app for real-world movement. Users move physically, capture H3 tiles on a map, earn score, compete on leaderboards.

## System Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Flutter App (Mobile)                  │
│  MapLibre │ Location │ Activity Session │ Score/Profile  │
└──────────────────────┬──────────────────────────────────┘
                       │ HTTPS/REST
┌──────────────────────▼──────────────────────────────────┐
│                   FastAPI Backend                        │
│  Auth │ Activity │ Tiles │ Leaderboard │ Telemetry       │
│  Fraud Detection │ H3 Logic │ Score Engine               │
└──────────────────────┬──────────────────────────────────┘
                       │ SQLAlchemy (async)
┌──────────────────────▼──────────────────────────────────┐
│           PostgreSQL 15 + PostGIS + H3-pg                │
│  users │ activities │ location_points │ tile_captures    │
│  leaderboard_snapshots │ fraud_flags │ telemetry_events  │
└─────────────────────────────────────────────────────────┘
```

**Data flow:**
1. User opens app → authenticates → sees map with H3 tiles
2. Taps "Go" → backend creates activity session
3. App batches GPS points → sends to `/activity/{id}/location`
4. Backend validates points (antifraude), stores them
5. App polls `/activity/{id}/capturable-tiles` → shows eligible tiles
6. User taps tile → `POST /activity/{id}/capture` → score updated
7. User stops → `POST /activity/{id}/stop` → session finalized

## Requirements

- Docker + Docker Compose v2
- Flutter SDK 3.19+
- Python 3.12+ (for running backend without Docker)
- `make` (optional, for shortcuts)

## Quick Start

### 1. Clone & setup env

```bash
git clone <repo>
cd cycler
cp backend/.env.example backend/.env
# Edit backend/.env with your values
```

### 2. Start backend + database

```bash
cd backend
docker compose up -d
```

### 3. Run migrations

```bash
docker compose exec api python -m alembic upgrade head
# or directly:
docker compose exec db psql -U cycler -d cyclerdb -f /migrations/001_initial.sql
```

### 4. Run Flutter app

```bash
cd mobile
flutter pub get
flutter run
```

Set `API_BASE_URL` in `mobile/lib/core/constants/app_constants.dart` to your backend URL.

## Environment Variables

| Variable | Description | Default |
|---|---|---|
| `DATABASE_URL` | PostgreSQL connection string | `postgresql+asyncpg://cycler:cycler@db:5432/cyclerdb` |
| `SECRET_KEY` | JWT signing key | **Change in production** |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | JWT TTL | `10080` (7 days) |
| `H3_RESOLUTION` | H3 tile resolution (9 = ~174m) | `9` |
| `MIN_TILE_DWELL_SECONDS` | Minimum seconds in tile to capture | `30` |
| `MAX_SPEED_MS` | Max valid speed in m/s (antifraude) | `20` (~72km/h) |
| `ENVIRONMENT` | `development` or `production` | `development` |

## Project Structure

```
cycler/
├── backend/
│   ├── app/
│   │   ├── main.py              # FastAPI app entry
│   │   ├── config.py            # Settings (pydantic-settings)
│   │   ├── database.py          # Async SQLAlchemy engine
│   │   ├── models/              # SQLAlchemy ORM models
│   │   ├── schemas/             # Pydantic request/response schemas
│   │   ├── routers/             # Route handlers
│   │   ├── services/            # Business logic
│   │   └── middleware/          # Auth, logging
│   ├── migrations/
│   │   └── 001_initial.sql      # Schema + extensions
│   ├── docker-compose.yml
│   ├── Dockerfile
│   ├── requirements.txt
│   └── .env.example
├── mobile/
│   ├── lib/
│   │   ├── main.dart
│   │   ├── app.dart
│   │   ├── core/                # Constants, theme, utils
│   │   ├── data/                # Models, repos, API services
│   │   ├── domain/              # Entities, use cases
│   │   └── presentation/        # Screens, widgets, providers
│   └── pubspec.yaml
└── docs/
    ├── api.md                   # API contract reference
    └── adr/                     # Architecture Decision Records
```

## Next Steps (Post-MVP)

- [ ] WebSocket for real-time tile updates
- [ ] OAuth (Google/Apple) login
- [ ] Tile ownership & PvP capture
- [ ] Weekly/monthly leaderboard resets
- [ ] Push notifications for challenges
- [ ] Tile visual themes & rarity tiers
- [ ] Team/clan system
- [ ] Server-side replay validation (stronger antifraude)
