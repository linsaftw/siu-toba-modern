#!/usr/bin/env bash
# ErroresContratoTest (proyectos/toba_referencia/test/rest/) contra baseline v3.5.2 y candidato.
# Instalacion NO interactiva: bin/toba instalacion instalar --no-interactive --alias-nucleo toba
# (sin --alias-nucleo el instalador pide "Nombre del Alias" por stdin; con stdin cerrado termina en EOF, exit 1).
# Postgres propio por ejecucion (contenedor toba-errc-pg-<run>, puerto PG_PORT). No toca otros contenedores.
# Todo en Docker: PHP y postgres. Fuentes por git archive (el repo no se edita); vendor = el del worktree
# (composer.lock identico, se verifica por sha256).
# Pesado: flock sobre .artifacts/heavy.lock del repo.
# Uso: modern/dropin/errores_contrato.sh
#      BASELINE_TAG=v3.5.2 CANDIDATE_REF=2b2113442 PG_PORT=7741 modern/dropin/errores_contrato.sh
#      TEST_REL=proyectos/toba_referencia/test/rest/ContratoSwaggerTest.php modern/dropin/errores_contrato.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FORK="$(cd "$HERE/../.." && pwd)"
BASE_TAG="${BASELINE_TAG:-v3.5.2}"
CAND_REF="${CANDIDATE_REF:-2b2113442}"
PG_IMAGE="${PG_IMAGE:-postgres:18}"
PG_PORT="${PG_PORT:-7741}"
TOBA_IMG="${TOBA_IMG:-siu-toba-baseline:3.5.2}"
RUN_ID="$(date +%Y%m%d%H%M%S)-$$"
PG_NAME="toba-errc-pg-$RUN_ID"
WORK="$FORK/.artifacts/errcontrato/$RUN_ID"
RESULT="$WORK/RESULTADOS.txt"
TEST_REL="${TEST_REL:-proyectos/toba_referencia/test/rest/ErroresContratoTest.php}"
mkdir -p "$FORK/.artifacts" "$WORK"
exec 9>"$FORK/.artifacts/heavy.lock"
flock 9
cleanup() { docker rm -f "$PG_NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
say() { printf '%s\n' "$*" | tee -a "$RESULT"; }

git -C "$FORK" rev-parse -q --verify "$BASE_TAG^{commit}" >/dev/null || { say "NOT_RUN: no existe el tag $BASE_TAG"; exit 2; }
git -C "$FORK" rev-parse -q --verify "$CAND_REF^{commit}" >/dev/null || { say "NOT_RUN: no existe la ref $CAND_REF"; exit 2; }
lock_fork="$(sha256sum "$FORK/composer.lock" | cut -d' ' -f1)"
[ -f "$FORK/vendor/autoload.php" ] || { say "NOT_RUN: falta $FORK/vendor/autoload.php"; exit 6; }

# ---------- fuentes: baseline (tag) y candidato (ref), en copias propias ----------
for side in base cand; do
  ref="$BASE_TAG"; [ "$side" = cand ] && ref="$CAND_REF"
  mkdir -p "$WORK/$side" "$WORK/out-$side"
  git -C "$FORK" archive "$ref" | tar -x -C "$WORK/$side"
  lock_ref="$(git -C "$FORK" show "$ref:composer.lock" | sha256sum | cut -d' ' -f1)"
  [ "$lock_ref" = "$lock_fork" ] || { say "NOT_RUN vendor: composer.lock de $ref distinto del worktree"; exit 6; }
  cp -a "$FORK/vendor" "$WORK/$side/vendor"
  say "fuente $side=$ref ($(git -C "$FORK" rev-parse "$ref^{commit}")) run=$RUN_ID"
done
# El test no existe en el tag baseline: se copia byte a byte del candidato (solo ese archivo de test; el codigo del producto no se toca).
TEST_SRC_SHA="$(sha256sum "$WORK/cand/$TEST_REL" | cut -d' ' -f1)"
if [ ! -f "$WORK/base/$TEST_REL" ]; then
  mkdir -p "$(dirname "$WORK/base/$TEST_REL")"
  cp -a "$WORK/cand/$TEST_REL" "$WORK/base/$TEST_REL"
  say "test copiado a baseline (no existe en $BASE_TAG): $TEST_REL sha256=$TEST_SRC_SHA"
fi

# ---------- Postgres propio ----------
docker run -d --name "$PG_NAME" -e POSTGRES_PASSWORD=postgres -p "127.0.0.1:$PG_PORT:5432" "$PG_IMAGE" >/dev/null \
  || { say "NOT_RUN postgres: docker run fallo ($PG_IMAGE en 127.0.0.1:$PG_PORT)"; exit 2; }
ready=0
for _ in $(seq 1 90); do
  if docker exec "$PG_NAME" pg_isready -U postgres -h 127.0.0.1 -q 2>/dev/null; then ready=1; break; fi
  sleep 1
done
[ "$ready" = 1 ] || { say "NOT_RUN postgres: no arranco $PG_NAME"; exit 2; }
say "postgres $PG_NAME ($PG_IMAGE) en 127.0.0.1:$PG_PORT"

# ---------- instalacion no interactiva + carga de proyecto + ErroresContratoTest ----------
# El instalador crea la base (-b) y el schema (--schema-toba) solo; NO pre-crear la base.
# Gate: el exit code del instalador y de proyecto cargar NO es confiable (en baseline ambos
# salen 0 con "ERROR ejecutando SQL" en el log). Se exige: sin "ERROR" en el log y apex_proyecto presente.
gate_log() { # gate_log <log> <db>
  local log="$1" db="$2" tablas
  if grep -q 'ERROR' "$log"; then echo "LOG_CON_ERROR"; return; fi
  tablas="$(docker exec "$PG_NAME" psql -X -At -U postgres -d "$db" -c "select count(*) from information_schema.tables where table_schema='desarrollo' and table_name='apex_proyecto'" 2>/dev/null)"
  [ "$tablas" = 1 ] && echo "OK" || echo "SIN_APEX_PROYECTO"
}
install_side() { # install_side <base|cand> <db>
  local side="$1" db="$2" out="$WORK/out-$1" rc
  printf 'postgres' > "$out/pgpass"; printf 'admin-errc' > "$out/adminpass"
  timeout 900 docker run --rm --network host -v "$WORK/$side:/app" -v "$out:/artifacts" -w /app \
    -e TOBA_INSTALACION_DIR=/app/instalacion "$TOBA_IMG" \
    sh -c "php bin/toba instalacion instalar -d 1 -t 0 -n errc -h 127.0.0.1 -p $PG_PORT -u postgres -b $db -c /artifacts/pgpass --usuario-admin admin -k /artifacts/adminpass --usuario-email-admin admin@example.invalid --alias-nucleo toba --schema-toba desarrollo --no-interactive" \
    </dev/null >"$out/01-instalar.log" 2>&1
  rc=$?
  echo "$rc" > "$out/01-instalar.rc"
  say "[$side] instalar rc=$rc gate_log=$(gate_log "$out/01-instalar.log" "$db") (log $out/01-instalar.log)"
  docker run --rm --network host -v "$WORK/$side:/app" -v "$out:/artifacts" -w /app \
    -e TOBA_INSTALACION_DIR=/app/instalacion "$TOBA_IMG" \
    sh -c "php bin/toba proyecto cargar -p toba_referencia -i desarrollo" </dev/null >"$out/02-cargar-referencia.log" 2>&1
  rc=$?
  echo "$rc" > "$out/02-cargar-referencia.rc"
  say "[$side] proyecto cargar toba_referencia rc=$rc gate_log=$(gate_log "$out/02-cargar-referencia.log" "$db") (log $out/02-cargar-referencia.log)"
}
run_test() { # run_test <arbol base|cand> [nombre de salida]
  local side="$1" name="${2:-$1}" out rc
  out="$WORK/out-$name"; mkdir -p "$out"
  docker run --rm --network host -v "$WORK/$side:/app" -w /app \
    -e TOBA_DIR=/app -e TOBA_INSTANCIA=desarrollo -e TOBA_INSTALACION_DIR=/app/instalacion \
    "$TOBA_IMG" php "$TEST_REL" </dev/null >"$out/errores_contrato.txt" 2>&1
  rc=$?
  echo "$rc" > "$out/errores_contrato.rc"
  say "[$name] ErroresContratoTest rc=$rc"
  grep -a -E '^(ok|FALLA) |pruebas,|Fatal error' "$out/errores_contrato.txt" | sed "s/^/[$name] /" | tee -a "$RESULT"
}
install_side base toba_errc_base
run_test base base
# Variante baseline + SOLO config: el default 'basic' de get_metodos_autenticacion es de codigo del
# candidato (0c1cce28c); en v3.5.2 la clave es obligatoria y el test muere en el primer pedido.
# Se fija autenticacion = basic en el servidor.ini del proyecto (copia de trabajo, no el codigo) para
# medir los 404 del baseline. Misma base, mismo test; la divergencia de codigo queda reportada aparte.
SRV="$WORK/base/instalacion/i__desarrollo/p__toba_referencia/rest/servidor.ini"
if [ -f "$SRV" ]; then
  sha_antes="$(sha256sum "$SRV" | cut -d' ' -f1)"
  # los archivos de la instalacion los creo el contenedor (root): se editan dentro de un contenedor
  docker run --rm -v "$WORK/base:/app" alpine sh -c \
    'f=/app/instalacion/i__desarrollo/p__toba_referencia/rest/servidor.ini; { echo "autenticacion = basic"; cat "$f"; } > "$f.tmp" && mv "$f.tmp" "$f"' \
    || say "[base-autent] FALLA editando servidor.ini"
  say "[base-autent] servidor.ini: autenticacion=basic agregada (sha antes=$sha_antes despues=$(sha256sum "$SRV" | cut -d' ' -f1))"
  run_test base base-autent
else
  say "[base-autent] NOT_RUN: no existe $SRV"
fi
install_side cand toba_errc_cand
run_test cand cand
say "artefactos: $WORK"
