#!/usr/bin/env bash
# PHPUnit de proyectos/toba_referencia (REST: personas, deportes, juegos_de_mesa) contra baseline v3.5.2 y candidato.
# Runner: imagen propia siu-toba-phpunit:local (modern/phpunit/Dockerfile). PHPUnit vive en /opt/phpunit dentro de la imagen.
# Instalacion Toba por imagen siu-toba-baseline:3.5.2 + postgres propio por ejecucion (no toca otros contenedores).
# Fuentes por git archive (el repo no se edita). vendor = copia del worktree solo si composer.lock coincide (sha256).
# Uso: modern/phpunit/run_phpunit.sh
#      BASELINE_TAG=v3.5.2 CANDIDATE_REF=modernization/integration PG_PORT=7751 modern/phpunit/run_phpunit.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FORK="$(cd "$HERE/../.." && pwd)"
BASE_TAG="${BASELINE_TAG:-v3.5.2}"
CAND_REF="${CANDIDATE_REF:-modernization/integration}"
PG_IMAGE="${PG_IMAGE:-postgres:18}"
PG_PORT="${PG_PORT:-7751}"
TOBA_IMG="${TOBA_IMG:-siu-toba-baseline:3.5.2}"
PHPUNIT_IMG="${PHPUNIT_IMG:-siu-toba-phpunit:local}"
RUN_ID="$(date +%Y%m%d%H%M%S)-$$"
PG_NAME="toba-phpu-pg-$RUN_ID"
WORK="$FORK/.artifacts/phpunit/$RUN_ID"
RESULT="$WORK/RESULTADOS.txt"
mkdir -p "$FORK/.artifacts" "$WORK"
exec 9>"$FORK/.artifacts/heavy.lock"
flock 9
cleanup() { docker rm -f "$PG_NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
say() { printf '%s\n' "$*" | tee -a "$RESULT"; }

git -C "$FORK" rev-parse -q --verify "$BASE_TAG^{commit}" >/dev/null || { say "NOT_RUN: no existe el tag $BASE_TAG"; exit 2; }
git -C "$FORK" rev-parse -q --verify "$CAND_REF^{commit}" >/dev/null || { say "NOT_RUN: no existe la ref $CAND_REF"; exit 2; }
docker image inspect "$PHPUNIT_IMG" >/dev/null 2>&1 || { say "NOT_RUN: falta la imagen $PHPUNIT_IMG (docker build modern/phpunit)"; exit 6; }
docker image inspect "$TOBA_IMG" >/dev/null 2>&1 || { say "NOT_RUN: falta la imagen $TOBA_IMG"; exit 6; }
lock_fork="$(sha256sum "$FORK/composer.lock" | cut -d' ' -f1)"

# ---------- fuentes: baseline (tag) y candidato (ref) ----------
for side in base cand; do
  ref="$BASE_TAG"; [ "$side" = cand ] && ref="$CAND_REF"
  mkdir -p "$WORK/$side" "$WORK/out-$side"
  git -C "$FORK" archive "$ref" | tar -x -C "$WORK/$side"
  lock_ref="$(git -C "$FORK" show "$ref:composer.lock" | sha256sum | cut -d' ' -f1)"
  if [ "$lock_ref" = "$lock_fork" ] && [ -f "$FORK/vendor/autoload.php" ]; then
    cp -a "$FORK/vendor" "$WORK/$side/vendor"; say "fuente $side=$ref ($(git -C "$FORK" rev-parse "$ref^{commit}")) vendor=copia del worktree (lock igual)"
  else
    say "fuente $side=$ref: composer.lock distinto, composer install en contenedor"
    timeout 900 docker run --rm --network host -v "$WORK/$side:/app" -w /app --entrypoint sh "$PHPUNIT_IMG" \
      -c 'composer install --prefer-dist --no-scripts --no-interaction' >"$WORK/out-$side/00-composer.log" 2>&1 || { say "NOT_RUN composer $side"; exit 6; }
  fi
done

# El test no existe en el tag baseline: se copia byte a byte del candidato (solo ese directorio de tests).
for side in base; do
  if [ ! -d "$WORK/$side/proyectos/toba_referencia/test/rest" ] || [ ! -f "$WORK/$side/proyectos/toba_referencia/test/php-unit.xml" ]; then
    say "NOT_RUN: falta proyectos/toba_referencia/test en $BASE_TAG"; exit 2
  fi
done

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

# ---------- instalacion + carga de proyecto toba_referencia (mismo procedimiento que errores_contrato.sh) ----------
gate_log() { # gate_log <log> <db>
  local log="$1" db="$2" tablas
  if grep -q 'ERROR' "$log"; then echo "LOG_CON_ERROR"; return; fi
  tablas="$(docker exec "$PG_NAME" psql -X -At -U postgres -d "$db" -c "select count(*) from information_schema.tables where table_schema='desarrollo' and table_name='apex_proyecto'" 2>/dev/null)"
  [ "$tablas" = 1 ] && echo "OK" || echo "SIN_APEX_PROYECTO"
}
install_side() { # install_side <base|cand> <db>
  local side="$1" db="$2" out="$WORK/out-$1" rc
  printf 'postgres' > "$out/pgpass"; printf 'admin-phpu' > "$out/adminpass"
  timeout 900 docker run --rm --network host -v "$WORK/$side:/app" -v "$out:/artifacts" -w /app \
    -e TOBA_INSTALACION_DIR=/app/instalacion "$TOBA_IMG" \
    sh -c "php bin/toba instalacion instalar -d 1 -t 0 -n phpu -h 127.0.0.1 -p $PG_PORT -u postgres -b $db -c /artifacts/pgpass --usuario-admin admin -k /artifacts/adminpass --usuario-email-admin admin@example.invalid --alias-nucleo toba --schema-toba desarrollo --no-interactive" \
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

# ---------- PHPUnit sobre la suite REST de toba_referencia ----------
run_phpunit() { # run_phpunit <base|cand> [nombre de salida]
  local side="$1" name="${2:-$1}" out rc
  out="$WORK/out-$name"; mkdir -p "$out"
  timeout 900 docker run --rm --network host -v "$WORK/$side:/app" -v "$out:/artifacts" -w /app/proyectos/toba_referencia/test \
    -e TOBA_DIR=/app -e TOBA_INSTANCIA=desarrollo -e TOBA_INSTALACION_DIR=/app/instalacion \
    "$PHPUNIT_IMG" -c php-unit.xml --bootstrap /opt/phpunit/phpunit-harness-bootstrap.php --log-junit /artifacts/junit.xml \
    rest/personas \
    </dev/null >"$out/phpunit.txt" 2>&1
  # PHPUnit acepta un solo <file|dir>: se pasa el directorio rest/personas (recursivo: personas, deportes, juegos_de_mesa).
  # Solo clases PHPUnit (extends rest_test_case). Los *Test.php sueltos de la rama candidato
  # (CatalogoItemsBaseTest, ErroresContratoTest, ContratoSwaggerTest) son scripts con exit code:
  # con <directory>. PHPUnit los incluye y el exit 0 enmascara el resultado; por eso no se corren aqui.
  rc=$?
  echo "$rc" > "$out/phpunit.rc"
  say "[$name] phpunit rc=$rc: $(grep -a -E '^(OK|Tests:|FAILURES|ERRORS)' "$out/phpunit.txt" | tr '\n' ' ')"
  grep -a -E 'Fatal error|^[0-9]+\) ' "$out/phpunit.txt" | head -40 | sed "s/^/[$name] /" | tee -a "$RESULT"
}

# Variante baseline/candidato + SOLO config: v3.5.2 exige la clave autenticacion en servidor.ini
# (sin ella toba_rest.php:178 falla antes de llegar al test). Se agrega autenticacion = basic en la
# copia de trabajo de AMBOS lados (mismo config); el codigo no se toca. Igual que errores_contrato.sh.
add_autent() { # add_autent <base|cand>
  local side="$1" srv="$WORK/$1/instalacion/i__desarrollo/p__toba_referencia/rest/servidor.ini"
  if [ ! -f "$srv" ]; then say "[$side-autent] NOT_RUN: no existe $srv"; return 1; fi
  docker run --rm -v "$WORK/$side:/app" alpine sh -c \
    'f=/app/instalacion/i__desarrollo/p__toba_referencia/rest/servidor.ini; grep -q "^autenticacion" "$f" || { echo "autenticacion = basic"; cat "$f"; } > "$f.tmp" && mv "$f.tmp" "$f"' \
    || say "[$side-autent] FALLA editando servidor.ini"
  say "[$side-autent] servidor.ini: $(docker run --rm -v "$WORK/$side:/app" alpine grep -c '^autenticacion' "/app/instalacion/i__desarrollo/p__toba_referencia/rest/servidor.ini") linea(s) autenticacion"
}

install_side base toba_phpu_base
run_phpunit base
add_autent base && run_phpunit base base-autent
install_side cand toba_phpu_cand
run_phpunit cand
add_autent cand && run_phpunit cand cand-autent
say "artefactos: $WORK"
