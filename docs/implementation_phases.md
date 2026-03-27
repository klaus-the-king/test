# CYCLER — Implementation Phases

## Phase 1: App mínimo rodando (semana 1)

**Goal:** Stack funcionando de ponta a ponta. Nenhum gameplay ainda.

- [ ] Docker Compose com PostgreSQL + PostGIS + API
- [ ] `POST /auth/register` e `POST /auth/login`
- [ ] Flutter: tela de login → mapa estático
- [ ] MapLibre GL renderizando mapa base
- [ ] `.env` configurado, health check passando

**Done quando:** abro o app, faço login, vejo mapa. CI verde.

---

## Phase 2: Gameplay funcionando (semana 2-3)

**Goal:** Loop principal: Go → mover → capturar → score.

- [ ] `POST /activity/start` e `POST /activity/stop`
- [ ] `POST /activity/{id}/location` com antifraude básico
- [ ] `GET /activity/{id}/capturable` com lógica de dwell
- [ ] `POST /activity/{id}/capture` com score
- [ ] Flutter: tela Go com preflight check
- [ ] Flutter: tiles H3 no mapa (GeoJSON via MapLibre)
- [ ] Flutter: overlay de score durante atividade
- [ ] Flutter: tap no tile → captura → feedback visual

**Done quando:** saio andando 5 min, capturo 3 tiles, vejo pontuação subir.

---

## Phase 3: Leaderboard, Perfil, Telemetria, Antifraude (semana 4)

**Goal:** App completo, "product-ready" para primeiros usuários reais.

- [ ] `GET /profile/me` com stats
- [ ] `GET /leaderboard` com snapshot + fallback live
- [ ] `POST /leaderboard/refresh` chamado por cron (pg_cron ou externo)
- [ ] `POST /telemetry/events` ingestão
- [ ] Flutter: tela Profile com stats + leaderboard integrado
- [ ] Fraud review: dashboard interno (admin SQL query por ora)
- [ ] Testes: pelo menos smoke tests nos endpoints críticos
- [ ] Deploy: Railway / Render / Fly.io (backend) + build do app

**Done quando:** 5 usuários usam o app no mundo real sem bugs críticos.

---

## Post-MVP (não faça antes de validar o core loop)

- WebSocket para tile updates em tempo real
- OAuth (Google/Apple)
- Tile ownership — tiles pertencem a um dono, outros podem reconquistar
- Weekly leaderboard reset
- Tile rarity (baseado em quão pouco visitado é o hex)
- Push notifications
- Team/clan system
- Replay validation server-side (anti-cheat mais robusto)
- Particionamento de `location_points` por mês
- Rate limiting por usuário
