#!/usr/bin/env bash
# Baseline reproducible de SIU-Toba (no modifica el codigo del tag ni upstream).
# Uso: modern/scripts/baseline.sh 3.5.2|3.4.3
# Requiere: docker + docker compose. Artefactos: <repo>/.artifacts/<tag>/ (logs de texto del harness upstream).
set -uo pipefail
TAG="${1:?uso: baseline.sh 3.5.2|3.4.3}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
COMPOSE="$ROOT/modern/docker/docker-compose.baseline.yaml"
OUT="$ROOT/.artifacts/$TAG"
IMG="siu-toba-baseline:$TAG"
mkdir -p "$OUT"
rm -f "$OUT/SUMMARY.txt"

DOCKER_TAG="$TAG"
case "$TAG" in
  3.5.2) SRC="$ROOT" ;;
  3.4.3)
    SRC="$(cd "$ROOT/.." && pwd)/siu-toba-worktrees/v3.4.3"
    [ -d "$SRC" ] || git -C "$ROOT" worktree add --detach "$SRC" v3.4.3 || exit 2
    ;;
  candidate)
    # Candidato: archivo limpio de CANDIDATE_REF (por defecto modernization/integration), sin tocar el worktree vivo.
    REF="${CANDIDATE_REF:-modernization/integration}"
    SRC="$ROOT/.artifacts/src-candidate"
    rm -rf "$SRC"; mkdir -p "$SRC"
    git -C "$ROOT" archive "$REF" | tar -x -C "$SRC" || exit 2
    DOCKER_TAG="3.5.2"
    ;;
  *) echo "tag no soportado: $TAG"; exit 2 ;;
esac

step() { echo "== $*" | tee -a "$OUT/SUMMARY.txt"; }

step "reset: instalacion y BD de prueba"
docker run --rm -v "$SRC:/r" -v "$OUT:/o" alpine sh -c "rm -rf /r/instalacion /r/entorno_toba.env; rm -f /o/[0-9]*.log" 2>/dev/null || true

step "PostgreSQL 18 (digest fijado)"
docker compose -f "$COMPOSE" up -d --wait pg && docker compose -f "$COMPOSE" exec -T pg psql -U postgres -c "DROP DATABASE IF EXISTS toba_trunk" -c "CREATE DATABASE toba_trunk" >>"$OUT/00-pg.log" 2>&1 && docker compose -f "$COMPOSE" up -d --wait pg >"$OUT/00-pg.log" 2>&1 || { echo "pg no levanta" | tee -a "$OUT/SUMMARY.txt"; exit 3; }
printf 'postgres' > "$OUT/pgpass"; printf 'admin-baseline' > "$OUT/adminpass"

step "build runner $TAG"
docker build -t "$IMG" "$ROOT/modern/docker/toba-$DOCKER_TAG">"$OUT/01-build.log" 2>&1 || { echo "build falla" | tee -a "$OUT/SUMMARY.txt"; exit 4; }

RUN=(docker run --rm --network host -v "$SRC:/app" -v "$OUT:/artifacts" -w /app
     -e TOBA_INSTALACION_DIR=/app/instalacion "$IMG")

step "entorno php/composer"
"${RUN[@]}" sh -c 'php -v; php -m; composer --version' >"$OUT/02-env.log" 2>&1

step "composer install (composer.lock, sin --ignore-platform-reqs, sin scripts)"
"${RUN[@]}" composer install --prefer-dist --no-scripts --no-interaction >"$OUT/03-composer.log" 2>&1
echo "composer rc=$?" >>"$OUT/SUMMARY.txt"

step "lint php (todos los .php de php/, proyectos/, bin/)"
"${RUN[@]}" sh -c 'find php proyectos bin -name "*.php" -print0 | xargs -0 -n1 -P4 sh -c "php -l \"\$0\" >/dev/null 2>&1 || echo BAD \"\$0\""; echo lint-done' >"$OUT/04-lint.log" 2>&1
echo "lint: $(grep -c '^BAD' "$OUT/04-lint.log") archivos con error de sintaxis" >>"$OUT/SUMMARY.txt"

step "instalacion toba (instalar, numerico -d 1)"
timeout 900 "${RUN[@]}" sh -c "php bin/toba instalacion instalar -d 1 -t 0 -n baseline -h 127.0.0.1 -p 7533 -u postgres -b toba_trunk -c /artifacts/pgpass --usuario-admin admin -k /artifacts/adminpass --usuario-email-admin baseline@example.invalid" >"$OUT/06-install.log" 2>&1
echo "instalar rc=$?" >>"$OUT/SUMMARY.txt"

step "bases.ini: fuente perfil_datos de toba_testing (el instalador no la genera; ver COMPAT-HARNESS.md)"
docker run --rm -v "$SRC/instalacion:/i" alpine sh -c 'grep -q "^\[desarrollo toba_testing perfil_datos\]" /i/bases.ini || printf "\n[desarrollo toba_testing perfil_datos]\nmotor = \"postgres7\"\nprofile = \"127.0.0.1\"\nusuario = \"postgres\"\nclave = \"postgres\"\nbase = \"toba_trunk\"\npuerto = \"7533\"\nencoding = \"LATIN1\"\nschema = \"desarrollo\"\n" >> /i/bases.ini' >"$OUT/06c-bases.log" 2>&1

step "cargar proyecto toba_testing en la instancia"
"${RUN[@]}" sh -c 'php bin/toba proyecto cargar -p toba_testing -i desarrollo' >"$OUT/06b-cargar-testing.log" 2>&1
echo "cargar toba_testing rc=$?" >>"$OUT/SUMMARY.txt"

step "suite upstream: toba test automaticos por categoria"
CATS=$("${RUN[@]}" sh -c 'find proyectos/toba_testing/php/testing -maxdepth 1 -mindepth 1 -type d -name "test_*" 2>/dev/null | xargs -n1 basename' 2>/dev/null | tr -d '\r' | sed 's/^test_//')
# -c espera el id de categoria (sufijo del directorio test_<cat>), ver toba_test_lista_casos::get_archivos
for c in $CATS; do
  "${RUN[@]}" sh -c "php bin/toba test automaticos -p toba_testing -i desarrollo -c $c" >"$OUT/07-$c.log" 2>&1
  echo "categoria $c exit=$?" >>"$OUT/SUMMARY.txt"
done
"${RUN[@]}" sh -c 'php bin/toba test automaticos -p toba_testing -i desarrollo -c todas' >"$OUT/07-todas.log" 2>&1
echo "categoria todas exit=$?" >>"$OUT/SUMMARY.txt"

step "fin baseline $TAG"
echo "artefactos: $OUT" | tee -a "$OUT/SUMMARY.txt"
