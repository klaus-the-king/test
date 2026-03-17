import asyncio
import anthropic
import json
import random
from datetime import datetime

client = anthropic.Anthropic()

LOCATIONS = {
    "centro":   {"name": "Praça Central",    "x": 0.50, "y": 0.47, "desc": "o coração movimentado da vila"},
    "templo":   {"name": "Templo Sagrado",   "x": 0.50, "y": 0.10, "desc": "o antigo templo dos ancestrais"},
    "mercado":  {"name": "Mercado",          "x": 0.83, "y": 0.28, "desc": "o mercado barulhento"},
    "campos":   {"name": "Campos",           "x": 0.80, "y": 0.73, "desc": "os campos verdes de cultivo"},
    "floresta": {"name": "Floresta",         "x": 0.17, "y": 0.75, "desc": "a floresta escura e misteriosa"},
    "rio":      {"name": "Rio",              "x": 0.07, "y": 0.42, "desc": "o rio de águas frias"},
    "casas":    {"name": "Casas",            "x": 0.50, "y": 0.80, "desc": "a área residencial da vila"},
}

AGENTS_DATA = [
    {
        "name": "Aldric",
        "age": 67,
        "gender": "homem",
        "personality": ["sábio", "cauteloso", "protetor", "tradicional", "teimoso"],
        "background": "Ancião da vila e guardião das tradições ancestrais. Viveu guerras e fomes. Coloca a comunidade acima de tudo. Desconfia profundamente de mudanças e de estranhos. Já viu demais para ser ingênuo.",
        "color": "#8B6914",
        "emoji": "🧙",
        "start_location": "centro",
    },
    {
        "name": "Mara",
        "age": 34,
        "gender": "mulher",
        "personality": ["intuitiva", "empática", "curiosa", "corajosa", "místico"],
        "background": "Curandeira e xamã da vila. Acredita que conversa com os espíritos dos ancestrais. Cura os doentes com ervas e rituais. Às vezes tem visões perturbadoras que a deixam com medo.",
        "color": "#7B1FA2",
        "emoji": "🌿",
        "start_location": "templo",
    },
    {
        "name": "Bran",
        "age": 28,
        "gender": "homem",
        "personality": ["trabalhador", "leal", "ansioso", "simples", "amoroso"],
        "background": "Fazendeiro dedicado, pai da Ela. Teme colheitas ruins que deixarão a família com fome. Desconfia de estranhos e de novidades que possam perturbar a ordem. Ama profundamente a família.",
        "color": "#2E7D32",
        "emoji": "🌾",
        "start_location": "campos",
    },
    {
        "name": "Lysa",
        "age": 22,
        "gender": "mulher",
        "personality": ["ambiciosa", "astuta", "sociável", "impulsiva", "questionadora"],
        "background": "Jovem comerciante que sonha em ir para cidades maiores. É muito curiosa sobre o mundo além da vila. Gosta de novidades, fofocas e histórias. Às vezes questiona as tradições.",
        "color": "#C62828",
        "emoji": "⚖️",
        "start_location": "mercado",
    },
    {
        "name": "Theron",
        "age": 35,
        "gender": "homem",
        "personality": ["vigilante", "desconfiado", "corajoso", "rígido", "leal"],
        "background": "Guarda e guerreiro da vila. Protege todos com fervor. Tem cicatrizes de batalha e traumas de guerra. Enxerga ameaças em todo lugar. Não confia facilmente e age primeiro, pensa depois.",
        "color": "#37474F",
        "emoji": "⚔️",
        "start_location": "centro",
    },
    {
        "name": "Ela",
        "age": 10,
        "gender": "menina",
        "personality": ["curiosa", "inocente", "energética", "imaginativa", "assustada"],
        "background": "Filha do fazendeiro Bran. Faz perguntas incômodas sobre tudo. Adora histórias de espíritos e aventuras. Tem medo do escuro e da floresta mas finge que não tem. Corre por toda a vila.",
        "color": "#F9A825",
        "emoji": "🌟",
        "start_location": "centro",
    },
    {
        "name": "Orna",
        "age": 55,
        "gender": "mulher",
        "personality": ["espiritual", "melancólica", "gentil", "sábia", "nostálgica"],
        "background": "Viúva profundamente religiosa. Perdeu o marido numa guerra há 10 anos. Canta canções antigas dos ancestrais. É a memória viva dos velhos tempos. Todos a respeitam mas poucos a entendem.",
        "color": "#4527A0",
        "emoji": "🕯️",
        "start_location": "templo",
    },
]


class Agent:
    def __init__(self, data: dict):
        self.id = data["name"].lower()
        self.name = data["name"]
        self.age = data["age"]
        self.gender = data["gender"]
        self.personality = data["personality"]
        self.background = data["background"]
        self.color = data["color"]
        self.emoji = data["emoji"]

        # Emotional state (0–100)
        self.emotions = {
            "felicidade": random.randint(40, 70),
            "medo":       random.randint(5,  30),
            "raiva":      random.randint(0,  20),
            "confiança":  random.randint(30, 70),
            "curiosidade":random.randint(40, 80),
            "tristeza":   random.randint(0,  25),
        }

        # Needs (0=satisfied, 100=urgent)
        self.needs = {
            "fome":    random.randint(10, 40),
            "cansaço": random.randint(10, 40),
            "social":  random.randint(10, 40),
        }

        self.memories: list[dict] = []
        self.beliefs = {
            "religião": "espíritos dos ancestrais",
            "opiniões": [],
        }
        self.relationships: dict[str, dict] = {}

        loc = data["start_location"]
        self.location = loc
        self.x = LOCATIONS[loc]["x"] + random.uniform(-0.04, 0.04)
        self.y = LOCATIONS[loc]["y"] + random.uniform(-0.04, 0.04)
        self.target_x = self.x
        self.target_y = self.y

        self.current_thought = ""
        self.current_activity = "chegando à vila"
        self.last_message = ""
        self.speaking_to: str | None = None
        self.inner_thoughts: list[dict] = []
        self.is_thinking = False

    # ── memory ────────────────────────────────────────────────────────────────

    def add_memory(self, event: str):
        self.memories.append({"time": datetime.now().strftime("%H:%M"), "event": event})
        if len(self.memories) > 60:
            self.memories.pop(0)

    def recent_memories(self, n=8) -> list[dict]:
        return self.memories[-n:]

    # ── thinking ──────────────────────────────────────────────────────────────

    def _build_prompt(self, nearby_agents: list, world_context: str, world_events: str,
                      valid_locations: list[str] | None = None) -> str:
        nearby_names = [a.name for a in nearby_agents if a.id != self.id]
        mem_text = "\n".join(f"- [{m['time']}] {m['event']}" for m in self.recent_memories())
        rel_text = "\n".join(
            f"- {name}: confiança={r.get('trust',50)}/100, afeição={r.get('affection',50)}/100"
            for name, r in list(self.relationships.items())[:8]
        )
        opinions = "\n".join(f"- {op}" for op in self.beliefs.get("opiniões", [])[-3:])
        opinions_block = ("Opiniões recentes:\n" + opinions) if opinions else ""
        all_locs = valid_locations or list(LOCATIONS.keys())
        loc_options = " ou ".join(all_locs)

        # Use fallback desc if location not in LOCATIONS
        loc_info = LOCATIONS.get(self.location, {"name": self.location, "desc": "local desconhecido"})

        emotions_text = "\n".join(f"- {k}: {v}/100" for k, v in self.emotions.items())
        needs_text    = "\n".join(f"- {k}: {v}/100" for k, v in self.needs.items())

        return f"""Você é {self.name}, {self.age} anos ({self.gender}).
Personalidade: {', '.join(self.personality)}
Sua história: {self.background}

EMOÇÕES ATUAIS (0=nenhuma, 100=intensa):
{emotions_text}

NECESSIDADES (0=satisfeita, 100=urgente):
{needs_text}

LOCALIZAÇÃO ATUAL: {loc_info['name']} — {loc_info['desc']}
PESSOAS POR PERTO: {', '.join(nearby_names) if nearby_names else 'ninguém'}

MEMÓRIAS RECENTES:
{mem_text or 'Nenhuma memória ainda.'}

CRENÇAS E VISÃO DE MUNDO:
- Religião/Espiritualidade: {self.beliefs['religião']}
{opinions_block}

RELACIONAMENTOS:
{rel_text or 'Ainda sem relacionamentos estabelecidos.'}

CONTEXTO DA VILA: {world_context}

EVENTOS/NOVIDADES RECENTES NO MUNDO:
{world_events or 'Nada de especial.'}

---
Seja 100% autêntico à sua personalidade e história.
Reaja de forma coerente com quem você é — não com o que seria "correto".
Um aldeão medieval simples não raciocina como um filósofo moderno.

Responda APENAS com JSON válido (sem texto adicional):
{{
  "pensamento_interno": "pensamento íntimo, pessoal e emocional — 1 a 3 frases — seja complexo e real",
  "acao": "ação concreta que você realiza agora (seja específico)",
  "fala": "o que você diz em voz alta (string vazia '' se estiver em silêncio)",
  "nova_localizacao": "{loc_options}",
  "dirigido_a": "nome de quem você fala, ou null",
  "mudanca_emocoes": {{
    "felicidade": número inteiro -8 a 8,
    "medo": número inteiro -8 a 8,
    "raiva": número inteiro -8 a 8,
    "confiança": número inteiro -8 a 8,
    "curiosidade": número inteiro -8 a 8,
    "tristeza": número inteiro -8 a 8
  }},
  "nova_opiniao": "nova crença ou opinião formada a partir dos eventos recentes (ou '' se nenhuma)"
}}"""

    def _call_claude_sync(self, prompt: str) -> str:
        response = client.messages.create(
            model="claude-haiku-4-5",
            max_tokens=600,
            messages=[{"role": "user", "content": prompt}],
        )
        return response.content[0].text.strip()

    async def think(self, nearby_agents: list, world_context: str, world_events: str,
                    valid_locations: list[str] | None = None) -> dict:
        self.is_thinking = True
        try:
            prompt = self._build_prompt(nearby_agents, world_context, world_events, valid_locations)
            raw = await asyncio.to_thread(self._call_claude_sync, prompt)

            # strip markdown fences if present
            if "```json" in raw:
                raw = raw.split("```json")[1].split("```")[0].strip()
            elif "```" in raw:
                raw = raw.split("```")[1].split("```")[0].strip()

            data = json.loads(raw)

            self.current_thought  = data.get("pensamento_interno", "")
            self.current_activity = data.get("acao", "")
            self.last_message     = data.get("fala", "")
            self.speaking_to      = data.get("dirigido_a")

            # All known locations (base + any expansion)
            all_known = valid_locations or list(LOCATIONS.keys())
            # Build merged location map for coordinate lookup
            from simulation import EXPANSION_LOCATIONS as _EXP
            all_loc_data = dict(LOCATIONS)
            for locs in _EXP.values():
                all_loc_data.update(locs)

            new_loc = data.get("nova_localizacao", self.location)
            if new_loc in all_known and new_loc in all_loc_data:
                self.location  = new_loc
                self.target_x  = all_loc_data[new_loc]["x"] + random.uniform(-0.05, 0.05)
                self.target_y  = all_loc_data[new_loc]["y"] + random.uniform(-0.05, 0.05)
                self.target_x  = max(0.04, min(0.96, self.target_x))
                self.target_y  = max(0.04, min(0.96, self.target_y))

            for emotion, delta in data.get("mudanca_emocoes", {}).items():
                if emotion in self.emotions:
                    self.emotions[emotion] = max(0, min(100, self.emotions[emotion] + int(delta)))

            opinion = data.get("nova_opiniao", "").strip()
            if opinion:
                self.beliefs.setdefault("opiniões", []).append(opinion)
                if len(self.beliefs["opiniões"]) > 8:
                    self.beliefs["opiniões"].pop(0)
                # If it's about religion/belief, update main field
                lower = opinion.lower()
                if any(w in lower for w in ("deus", "espírito", "crer", "crença", "religião", "sagrado", "divino", "orar")):
                    self.beliefs["religião"] = opinion

            if self.last_message:
                self.add_memory(f"Disse: '{self.last_message}'")
            if self.current_activity:
                self.add_memory(f"Ação: {self.current_activity}")

            self.inner_thoughts.append({
                "time": datetime.now().strftime("%H:%M:%S"),
                "thought": self.current_thought,
            })
            if len(self.inner_thoughts) > 15:
                self.inner_thoughts.pop(0)

            return data

        except Exception as e:
            print(f"[ERROR] {self.name} thinking failed: {e}")
            self.current_activity = "perdido em pensamentos"
            self.last_message = ""
            return {}
        finally:
            self.is_thinking = False

    # ── serialisation ─────────────────────────────────────────────────────────

    def to_dict(self) -> dict:
        return {
            "id":               self.id,
            "name":             self.name,
            "age":              self.age,
            "gender":           self.gender,
            "color":            self.color,
            "emoji":            self.emoji,
            "background":       self.background,
            "personality":      self.personality,
            "emotions":         self.emotions,
            "needs":            self.needs,
            "location":         self.location,
            "x":                self.x,
            "y":                self.y,
            "target_x":         self.target_x,
            "target_y":         self.target_y,
            "current_thought":  self.current_thought,
            "current_activity": self.current_activity,
            "last_message":     self.last_message,
            "speaking_to":      self.speaking_to,
            "beliefs":          self.beliefs,
            "inner_thoughts":   self.inner_thoughts[-3:],
            "recent_memories":  self.recent_memories(5),
            "relationships":    self.relationships,
            "is_thinking":      self.is_thinking,
        }


# ── newcomer pool for village growth ─────────────────────────────────────────

NEWCOMER_POOL = [
    {
        "name": "Finn",   "age": 19, "gender": "homem",
        "personality": ["aventureiro", "ingênuo", "otimista", "impulsivo"],
        "background": "Jovem que chegou de longe buscando um novo começo após perder sua família numa tragédia. Ainda aprende os costumes locais e é visto com desconfiança por alguns.",
        "color": "#00838F", "emoji": "🏹", "start_location": "centro",
    },
    {
        "name": "Sena",   "age": 31, "gender": "mulher",
        "personality": ["pragmática", "discreta", "habilidosa", "desconfiada"],
        "background": "Ferreiro que chegou à vila em busca de trabalho. Competente mas fechada; esconde um passado doloroso. Fala pouco mas observa tudo.",
        "color": "#BF360C", "emoji": "🔨", "start_location": "mercado",
    },
    {
        "name": "Pax",    "age": 44, "gender": "homem",
        "personality": ["filósofo", "excêntrico", "pacífico", "tagarela"],
        "background": "Viajante que decidiu se estabelecer após décadas andando pelo mundo. Tem histórias e sabedoria, mas também opiniões polêmicas que incomodam os mais conservadores.",
        "color": "#558B2F", "emoji": "📜", "start_location": "templo",
    },
    {
        "name": "Vera",   "age": 16, "gender": "menina",
        "personality": ["séria", "ambiciosa", "inteligente", "solitária"],
        "background": "Órfã que cresceu sozinha nas bordas da vila. Aprendeu a ler com pedaços de manuscritos encontrados no lixo. Quer entender o mundo mas ninguém a leva a sério.",
        "color": "#AD1457", "emoji": "🕯️", "start_location": "casas",
    },
    {
        "name": "Orin",   "age": 52, "gender": "homem",
        "personality": ["mercenário", "frio", "calculista", "leal por interesse"],
        "background": "Ex-soldado que trocou a espada pela enxada. Carrega cicatrizes de guerras que prefere não mencionar. Ajuda quem paga. Desconfiado por natureza.",
        "color": "#4E342E", "emoji": "⚔️", "start_location": "casas",
    },
    {
        "name": "Lena",   "age": 26, "gender": "mulher",
        "personality": ["alegre", "generosa", "fofoqueira", "imprudente"],
        "background": "Doceira que veio de outra aldeia depois de um casamento fracassado. Usa comida e risos para conquistar a todos. Às vezes fala mais do que deveria.",
        "color": "#F57F17", "emoji": "🍞", "start_location": "mercado",
    },
    {
        "name": "Tomas",  "age": 38, "gender": "homem",
        "personality": ["religioso", "fanático", "gentil com os seus", "intolerante"],
        "background": "Carpinteiro devoto que acredita que Deus o guia em cada golpe de martelo. Dedica metade dos lucros ao templo. Não tolera quem questiona a fé.",
        "color": "#6D4C41", "emoji": "🪵", "start_location": "templo",
    },
    {
        "name": "Nira",   "age": 8, "gender": "menina",
        "personality": ["tímida", "observadora", "criativa", "sensível"],
        "background": "Filha de um comerciante recém-chegado. Ainda não fez amigos na vila. Passa horas desenhando nas margens do rio. Tem medo de falar com estranhos.",
        "color": "#9C27B0", "emoji": "🎨", "start_location": "rio",
    },
    {
        "name": "Drac",   "age": 60, "gender": "homem",
        "personality": ["cínico", "experiente", "irônico", "solitário"],
        "background": "Antigo conselheiro que perdeu o cargo por dizer verdades incômodas. Vive à margem da vila, mas sua sabedoria é procurada às escondidas por quem não quer que saibam.",
        "color": "#546E7A", "emoji": "🦅", "start_location": "floresta",
    },
    {
        "name": "Zara",   "age": 23, "gender": "mulher",
        "personality": ["corajosa", "impulsiva", "leal", "protetora"],
        "background": "Caçadora que protege a vila das feras da floresta. Age antes de pensar. Tem um senso de justiça afiado e não tem medo de confrontar quem errar.",
        "color": "#2E7D32", "emoji": "🏹", "start_location": "floresta",
    },
]


def create_newcomer(day: int, existing_names: set) -> Agent | None:
    available = [d for d in NEWCOMER_POOL if d["name"] not in existing_names]
    if not available:
        return None
    data = random.choice(available)
    agent = Agent(data)
    agent.add_memory(f"[Dia {day}] Cheguei a esta vila buscando um novo começo.")
    return agent
