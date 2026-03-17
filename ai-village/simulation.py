import asyncio
import random
from datetime import datetime
from agents import Agent, AGENTS_DATA, LOCATIONS, create_newcomer

# Locations unlocked as population grows
EXPANSION_LOCATIONS = {
    9: {
        "forja": {"name": "Forja", "x": 0.65, "y": 0.52, "desc": "a forja barulhenta do ferreiro"},
    },
    13: {
        "taverna": {"name": "Taverna", "x": 0.30, "y": 0.30, "desc": "a taverna quente e barulhenta"},
    },
    18: {
        "muralha": {"name": "Muralha", "x": 0.50, "y": 0.60, "desc": "a muralha de pedra que protege a vila"},
    },
    25: {
        "biblioteca": {"name": "Biblioteca", "x": 0.70, "y": 0.20, "desc": "a recém-construída biblioteca da cidade"},
    },
}

VILLAGE_STAGES = [
    (1,  4,  "Acampamento"),
    (5,  8,  "Aldeia Pequena"),
    (9,  12, "Aldeia"),
    (13, 17, "Vila"),
    (18, 24, "Vila Grande"),
    (25, 39, "Cidade Pequena"),
    (40, 99, "Cidade"),
]


def get_stage(pop: int) -> str:
    for lo, hi, name in VILLAGE_STAGES:
        if lo <= pop <= hi:
            return name
    return "Metrópole"


class VillageSimulation:
    def __init__(self):
        self.agents: list[Agent] = []
        self.world_events: list[str] = []
        self.world_log: list[dict] = []
        self._agent_idx = 0
        self._tick = 0
        self.time_of_day = "manhã"
        self.weather = "ensolarado"
        self.day = 1
        self.locations: dict = dict(LOCATIONS)
        self.village_stage = "Aldeia Pequena"

    # ── init ──────────────────────────────────────────────────────────────────

    def initialize(self):
        self.agents = [Agent(d) for d in AGENTS_DATA]
        for agent in self.agents:
            for other in self.agents:
                if other.id != agent.id:
                    agent.relationships[other.name] = {
                        "trust":    random.randint(30, 70),
                        "affection": random.randint(30, 70),
                    }
        self.village_stage = get_stage(len(self.agents))
        self.log("🌅 A simulação da vila começou. Os aldeões despertam…")
        print(f"[VILLAGE] Initialized with {len(self.agents)} agents.")

    # ── helpers ───────────────────────────────────────────────────────────────

    def nearby(self, agent: Agent) -> list[Agent]:
        return [a for a in self.agents if a.id != agent.id and a.location == agent.location]

    def world_context(self) -> str:
        loc_names = ", ".join(v["name"] for v in self.locations.values())
        return (
            f"Dia {self.day} da simulação. "
            f"Período: {self.time_of_day}. "
            f"Clima: {self.weather}. "
            f"Estágio da vila: {self.village_stage} ({len(self.agents)} habitantes). "
            f"Locais disponíveis: {loc_names}. "
            "Uma comunidade isolada numa floresta medieval, longe de qualquer cidade grande."
        )

    def recent_events_text(self) -> str:
        return "\n".join(self.world_events[-5:]) if self.world_events else ""

    def log(self, text: str):
        self.world_log.append({
            "time": datetime.now().strftime("%H:%M:%S"),
            "text": text,
        })
        if len(self.world_log) > 200:
            self.world_log.pop(0)
        print(f"[LOG] {text}")

    # ── external events ───────────────────────────────────────────────────────

    def add_world_event(self, event: str):
        ts = datetime.now().strftime("%H:%M")
        stamped = f"[{ts}] {event}"
        self.world_events.append(stamped)
        if len(self.world_events) > 20:
            self.world_events.pop(0)
        self.log(f"🌍 EVENTO EXTERNO: {event}")
        for a in self.agents:
            a.add_memory(f"[EVENTO] {event}")

    # ── village growth ────────────────────────────────────────────────────────

    def _try_grow(self):
        pop = len(self.agents)

        # Unlock new locations based on population
        for threshold, new_locs in EXPANSION_LOCATIONS.items():
            for key, loc_data in new_locs.items():
                if pop >= threshold and key not in self.locations:
                    self.locations[key] = loc_data
                    self.log(f"🏗️ A vila cresceu! {loc_data['name']} foi construída.")
                    self.add_world_event(
                        f"A construção de {loc_data['name']} foi concluída — "
                        f"a vila continua a crescer!"
                    )

        # Add a newcomer roughly every 20 ticks when conditions are met
        # (roughly every 3–4 days, with some randomness)
        if pop < 30 and random.random() < 0.12:
            existing_names = {a.name for a in self.agents}
            newcomer = create_newcomer(self.day, existing_names)
            if newcomer:
                # Validate newcomer location exists
                if newcomer.location not in self.locations:
                    newcomer.location = "centro"
                    newcomer.target_x = self.locations["centro"]["x"]
                    newcomer.target_y = self.locations["centro"]["y"]

                # Wire up relationships
                for existing in self.agents:
                    newcomer.relationships[existing.name] = {
                        "trust": random.randint(20, 50),
                        "affection": random.randint(20, 50),
                    }
                    existing.relationships[newcomer.name] = {
                        "trust": random.randint(15, 45),
                        "affection": random.randint(20, 50),
                    }

                self.agents.append(newcomer)
                new_stage = get_stage(len(self.agents))
                self.log(f"🧑 {newcomer.name} chegou à vila! (população: {len(self.agents)})")
                self.add_world_event(
                    f"{newcomer.name}, um(a) {newcomer.age} anos, chegou à vila buscando um novo começo."
                )

                if new_stage != self.village_stage:
                    self.village_stage = new_stage
                    self.log(f"🏘️ A vila evoluiu para: {self.village_stage}!")
                    self.add_world_event(
                        f"A comunidade atingiu um novo marco — "
                        f"somos agora uma {self.village_stage}!"
                    )

    # ── simulation step ───────────────────────────────────────────────────────

    async def step(self) -> dict:
        if not self.agents:
            return self.get_state()

        self._tick += 1

        # Update time of day every ~30 ticks
        times = ["madrugada", "manhã", "tarde", "noite"]
        self.time_of_day = times[(self._tick // 30) % len(times)]

        # Advance day
        if self._tick % 120 == 0:
            self.day += 1
            self.log(f"🌙 Dia {self.day} começa na {self.village_stage}…")

        # Try village growth every ~20 ticks
        if self._tick % 20 == 0:
            self._try_grow()

        # Pick next agent (round-robin)
        agent = self.agents[self._agent_idx % len(self.agents)]
        self._agent_idx += 1

        print(f"[TICK {self._tick}] {agent.name} está pensando…")

        # Build location list for agent prompt (only existing locations)
        result = await agent.think(
            self.nearby(agent),
            self.world_context(),
            self.recent_events_text(),
            list(self.locations.keys()),
        )

        # Log what happened
        if result:
            fala    = result.get("fala", "").strip()
            acao    = result.get("acao", "").strip()
            para    = result.get("dirigido_a")
            opiniao = result.get("nova_opiniao", "").strip()

            if fala:
                target_str = f" → {para}" if para else ""
                self.log(f'💬 {agent.name}{target_str}: "{fala}"')
            if acao:
                self.log(f"⚡ {agent.name}: {acao}")
            if opiniao:
                self.log(f"🧠 {agent.name} formou uma opinião: {opiniao}")

            # Validate agent location
            if agent.location not in self.locations:
                agent.location = "centro"

            # Strengthen relationship if agent spoke to someone
            if para:
                target = next((a for a in self.agents if a.name == para), None)
                if target:
                    if para in agent.relationships:
                        agent.relationships[para]["trust"] = min(
                            100, agent.relationships[para]["trust"] + random.randint(1, 4)
                        )
                    if agent.name in target.relationships:
                        target.relationships[agent.name]["trust"] = min(
                            100, target.relationships[agent.name]["trust"] + random.randint(1, 3)
                        )

        # Drift needs and interpolate positions for all agents
        for a in self.agents:
            a.needs["fome"]    = min(100, a.needs["fome"]    + random.uniform(0.3, 1.0))
            a.needs["cansaço"] = min(100, a.needs["cansaço"] + random.uniform(0.2, 0.6))
            a.needs["social"]  = max(0,   a.needs["social"]  - random.uniform(0.0, 0.3))
            a.x += (a.target_x - a.x) * 0.25
            a.y += (a.target_y - a.y) * 0.25

        return self.get_state()

    # ── serialisation ─────────────────────────────────────────────────────────

    def get_state(self) -> dict:
        return {
            "type":          "state",
            "agents":        [a.to_dict() for a in self.agents],
            "world_log":     self.world_log[-30:],
            "world_events":  self.world_events[-5:],
            "time_of_day":   self.time_of_day,
            "weather":       self.weather,
            "day":           self.day,
            "tick":          self._tick,
            "village_stage": self.village_stage,
            "population":    len(self.agents),
            "locations": {
                k: {"name": v["name"], "x": v["x"], "y": v["y"]}
                for k, v in self.locations.items()
            },
        }
