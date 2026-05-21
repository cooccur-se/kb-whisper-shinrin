#!/usr/bin/env bash
# setup.sh - Sätt upp Eneo lokalt på Mac med Ollama
set -euo pipefail

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

info()    { echo -e "${GREEN}[✓]${NC} $1"; }
warn()    { echo -e "${YELLOW}[!]${NC} $1"; }
error()   { echo -e "${RED}[✗]${NC} $1"; exit 1; }
section() { echo -e "\n${GREEN}=== $1 ===${NC}"; }

# ----------------------------------------------------------------
# 1. Kontrollera förutsättningar
# ----------------------------------------------------------------
section "Kontrollerar förutsättningar"

command -v docker >/dev/null 2>&1 || error "Docker saknas. Installera Docker Desktop: https://www.docker.com/products/docker-desktop/"
command -v ollama >/dev/null 2>&1 || error "Ollama saknas. Installera från: https://ollama.ai"
command -v openssl >/dev/null 2>&1 || error "openssl saknas (ingår normalt i macOS)"

# Kontrollera att Docker körs
docker info >/dev/null 2>&1 || error "Docker körs inte. Starta Docker Desktop och försök igen."

info "Docker, Ollama och openssl hittades"

# ----------------------------------------------------------------
# 2. Skapa env-filer med genererade hemligheter
# ----------------------------------------------------------------
section "Skapar konfigurationsfiler"

# Generera delade hemligheter
JWT_SECRET=$(openssl rand -hex 32)
URL_SIGNING_KEY=$(openssl rand -hex 32)
DB_PASSWORD=$(openssl rand -base64 24 | tr -d '/+=' | head -c 32)

# env_db.env
if [ ! -f env_db.env ]; then
    sed "s/CHANGE_ME_DB_PASSWORD/${DB_PASSWORD}/g" env_db.template > env_db.env
    info "env_db.env skapad"
else
    warn "env_db.env finns redan – hoppar över"
    DB_PASSWORD=$(grep POSTGRES_PASSWORD env_db.env | cut -d= -f2)
fi

# env_backend.env
if [ ! -f env_backend.env ]; then
    sed \
        -e "s/CHANGE_ME_JWT_SECRET/${JWT_SECRET}/g" \
        -e "s/CHANGE_ME_URL_SIGNING_KEY/${URL_SIGNING_KEY}/g" \
        -e "s/CHANGE_ME_DB_PASSWORD/${DB_PASSWORD}/g" \
        env_backend.template > env_backend.env
    info "env_backend.env skapad"
else
    warn "env_backend.env finns redan – hoppar över"
    JWT_SECRET=$(grep "^JWT_SECRET=" env_backend.env | cut -d= -f2)
fi

# env_frontend.env
if [ ! -f env_frontend.env ]; then
    sed "s/CHANGE_ME_JWT_SECRET/${JWT_SECRET}/g" env_frontend.template > env_frontend.env
    info "env_frontend.env skapad"
else
    warn "env_frontend.env finns redan – hoppar över"
fi

# ----------------------------------------------------------------
# 3. Kontrollera och starta Ollama
# ----------------------------------------------------------------
section "Kontrollerar Ollama"

if curl -s http://localhost:11434 >/dev/null 2>&1; then
    info "Ollama körs redan på port 11434"
else
    warn "Ollama svarar inte. Startar ollama serve i bakgrunden..."
    ollama serve &>/tmp/ollama.log &
    OLLAMA_PID=$!
    sleep 4
    if curl -s http://localhost:11434 >/dev/null 2>&1; then
        info "Ollama startad (PID: $OLLAMA_PID)"
    else
        error "Kunde inte starta Ollama. Kör 'ollama serve' manuellt i en annan terminal."
    fi
fi

# Kontrollera om det finns modeller, annars ladda ner en
MODEL_COUNT=$(ollama list 2>/dev/null | tail -n +2 | grep -c . || echo 0)
if [ "$MODEL_COUNT" -eq 0 ]; then
    warn "Inga Ollama-modeller hittades."
    echo ""
    echo "Välj modell att ladda ner (eller tryck Enter för att hoppa över):"
    echo "  1) llama3.2        (~2 GB)  - Snabb, bra för de flesta uppgifter"
    echo "  2) llama3.2:1b     (~0.8 GB) - Mycket snabb, begränsad kapacitet"
    echo "  3) mistral         (~4.1 GB) - Bra balans hastighet/kvalitet"
    echo "  4) gemma3:4b       (~2.5 GB) - Google Gemma"
    echo "  5) Hoppa över"
    echo ""
    read -rp "Val [1]: " MODEL_CHOICE
    MODEL_CHOICE=${MODEL_CHOICE:-1}

    case $MODEL_CHOICE in
        1) ollama pull llama3.2 && info "llama3.2 nedladdad" ;;
        2) ollama pull llama3.2:1b && info "llama3.2:1b nedladdad" ;;
        3) ollama pull mistral && info "mistral nedladdad" ;;
        4) ollama pull gemma3:4b && info "gemma3:4b nedladdad" ;;
        *) warn "Hoppar över modellnedladdning. Kör 'ollama pull <modell>' senare." ;;
    esac
else
    info "Hittade $MODEL_COUNT Ollama-modell(er)"
    ollama list 2>/dev/null | tail -n +2 | awk '{print "    - " $1}'
fi

# ----------------------------------------------------------------
# 4. Starta Eneo med Docker Compose
# ----------------------------------------------------------------
section "Startar Eneo"

echo "Laddar ned Docker-images (kan ta några minuter första gången)..."
docker compose -f docker-compose.local.yml pull

echo "Startar tjänster..."
docker compose -f docker-compose.local.yml up -d

# Vänta på att backend initieras
echo "Väntar på databasinitiering..."
TIMEOUT=60
ELAPSED=0
until docker compose -f docker-compose.local.yml ps db_init 2>/dev/null | grep -q "Exit 0\|exited"; do
    if [ $ELAPSED -ge $TIMEOUT ]; then
        warn "Timeout – kontrollera loggarna: docker compose -f docker-compose.local.yml logs db_init"
        break
    fi
    sleep 2
    ELAPSED=$((ELAPSED + 2))
    printf "."
done
echo ""

# ----------------------------------------------------------------
# 5. Klar!
# ----------------------------------------------------------------
section "Klar!"

echo ""
echo "  Eneo är nu igång:"
echo ""
echo "  URL:       http://localhost:3000"
echo "  E-post:    user@example.com"
echo "  Lösenord:  Password1!"
echo ""
echo "  Nästa steg:"
echo "  1. Öppna http://localhost:3000 i din webbläsare"
echo "  2. Logga in och byt lösenord direkt"
echo "  3. Gå till Admin → Modeller och lägg till din Ollama-modell:"
echo "     - Provider: vLLM / OpenAI-kompatibel"
echo "     - URL: http://host.docker.internal:11434"
echo "     - Modell: llama3.2 (eller annan nedladdad modell)"
echo ""
echo "  Användbara kommandon:"
echo "  Stoppa:  docker compose -f docker-compose.local.yml down"
echo "  Loggar:  docker compose -f docker-compose.local.yml logs -f"
echo "  Status:  docker compose -f docker-compose.local.yml ps"
echo ""
