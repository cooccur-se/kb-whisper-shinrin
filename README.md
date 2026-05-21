# Eneo AI – Lokal Mac-setup med Ollama

Lokal konfiguration för att köra [Eneo](https://github.com/eneo-ai/eneo) – en öppen AI-plattform – på din Mac med [Ollama](https://ollama.ai) som lokal LLM.

## Förutsättningar

| Verktyg | Version | Länk |
|---------|---------|------|
| Docker Desktop | ≥ 4.x | https://www.docker.com/products/docker-desktop/ |
| Ollama | senaste | https://ollama.ai |
| macOS | 13+ | – |

## Snabbstart

```bash
# 1. Klona detta repo
git clone https://github.com/cooccur-se/kb-whisper-shinrin.git
cd kb-whisper-shinrin

# 2. Gör setup-skriptet körbart
chmod +x setup.sh

# 3. Kör setup (genererar hemligheter, laddar ner modell, startar Eneo)
./setup.sh
```

Eneo öppnas på **http://localhost:3000**

Standard-inloggning: `user@example.com` / `Password1!`

## Vad setup.sh gör

1. Kontrollerar att Docker och Ollama är installerade och körs
2. Genererar unika hemligheter (JWT, DB-lösenord) och skapar `env_*.env`-filer
3. Erbjuder att ladda ner en Ollama-modell om ingen finns
4. Startar alla Docker-tjänster via `docker-compose.local.yml`

## Konfigurera Ollama-modell i Eneo

Efter inloggning:

1. Gå till **Admin → Modeller**
2. Klicka **Lägg till modell**
3. Välj provider: **vLLM** (OpenAI-kompatibel)
4. Ange:
   - **URL**: `http://host.docker.internal:11434`
   - **API-nyckel**: `ollama-local-key` (samma som i `env_backend.env`)
   - **Modellnamn**: t.ex. `llama3.2`

## Projektstruktur

```
.
├── docker-compose.local.yml   # Docker Compose utan Traefik (lokal HTTP)
├── env_backend.template       # Backend-konfiguration med Ollama-inställningar
├── env_frontend.template      # Frontend-konfiguration för localhost
├── env_db.template            # PostgreSQL-konfiguration
├── setup.sh                   # Automatiserat setup-skript
└── .gitignore                 # Exkluderar *.env-filer (innehåller hemligheter)
```

Genererade filer (skapas av `setup.sh`, aldrig committade):
- `env_backend.env`
- `env_frontend.env`
- `env_db.env`

## Användbara kommandon

```bash
# Visa status
docker compose -f docker-compose.local.yml ps

# Följ loggar
docker compose -f docker-compose.local.yml logs -f

# Stoppa allt
docker compose -f docker-compose.local.yml down

# Stoppa och radera all data
docker compose -f docker-compose.local.yml down -v

# Ladda ned fler Ollama-modeller
ollama pull mistral
ollama pull gemma3:4b
ollama list
```

## Arkitektur

```
Mac (din dator)
├── Ollama        :11434  (lokal LLM-server)
└── Docker Desktop
    ├── frontend  :3000   (SvelteKit UI)
    ├── backend   :8000   (FastAPI)
    ├── worker           (ARQ bakgrundsuppgifter)
    ├── db               (PostgreSQL + pgvector)
    └── redis            (cache och jobbkö)
```

Docker-containers når Ollama via `host.docker.internal:11434`.

## Felsökning

**Tjänst startar inte:**
```bash
docker compose -f docker-compose.local.yml logs <tjänst>
# t.ex: docker compose -f docker-compose.local.yml logs backend
```

**Ollama svarar inte:**
```bash
ollama serve          # Starta Ollama
ollama list           # Visa tillgängliga modeller
ollama pull llama3.2  # Ladda ned en modell
```

**Återställ till fabriksinställningar:**
```bash
docker compose -f docker-compose.local.yml down -v
rm -f env_backend.env env_frontend.env env_db.env
./setup.sh
```

## Källa

Baserad på [eneo-ai/eneo](https://github.com/eneo-ai/eneo) (AGPL-3.0).
