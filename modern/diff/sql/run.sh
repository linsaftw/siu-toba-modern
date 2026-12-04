#!/usr/bin/env bash
# Fingerprint SQL/esquema: baseline (TAG, v3.5.2) vs candidato (CAND_REF, HEAD) sobre Postgres propio.
# Dos fases, cada una sobre DB propia dentro del mismo contenedor postgres:
#   A) DDL: php/modelo/ddl/pgsql_a*.sql y pgsql_t*.sql (LATIN1) + fixture sintetico. Esquema public.
#   B) Instalador no interactivo (como modern/dropin/errores_contrato.sh): bin/toba instalacion instalar
#      + proyecto cargar -p toba_referencia. Esquema desarrollo y filas de metadatos (apex_*).
# Por fase y lado se computa un fingerprint etiquetado por seccion (esquema pg_dump -s, conteo y md5
# de filas por tabla, secuencias, relacl, indices, constraints). El diferencial base vs cand se clasifica
# por linea: intencional (INTENCIONAL.txt) | regresion. Sin lineas distintas => IDENTICO.
# Uso: modern/diff/sql/run.sh
#      REPO=/ruta/worktree CANDIDATE_REF=HEAD BASELINE_TAG=v3.5.2 PG_PORT=7742 modern/diff/sql/run.sh
# Salida: <REPO>/.artifacts/sqldiff/<run>/RESULTADOS.txt
# Pesado: flock sobre <REPO>/.artifacts/heavy.lock. Postgres propio (contenedor se borra al salir).
# Sin sleeps: la espera de Postgres es un bucle de pg_isready por TCP (solo responde el servidor real).
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="${REPO:-/run/media/linsaftw/SDD/GitHub/LinsaFTW/siu-toba-wt-integration}"
TAG="${BASELINE_TAG:-v3.5.2}"
CAND_REF="${CANDIDATE_REF:-HEAD}"
PG_IMAGE="${PG_IMAGE:-postgres:18@sha256:64c8b0d31e4ab6ea665e8426ea406a94bf52de3c05b3a4a8bf713704eefa9328}"
TOBA_IMG="${TOBA_IMG:-siu-toba-baseline:3.5.2}"
PG_PORT="${PG_PORT:-7742}"
FIXTURE="${FIXTURE:-$REPO/modern/dropin/fixture/fixture_sintetico.sql}"
RUN_ID="$(date +%Y%m%d%H%M%S)-$$"
PG_NAME="toba-sqldiff-pg-$RUN_ID"
OUT="$REPO/.artifacts/sqldiff/$RUN_ID"
RESULT="$OUT/RESULTADOS.txt"
WL="$OUT/intencional.re"
CUR_DB=""
VERDICTS=""

mkdir -p "$REPO/.artifacts" "$OUT"
exec 9>"$REPO/.artifacts/heavy.lock"
flock -w "${HEAVY_LOCK_TIMEOUT:-1800}" 9 || { echo "NOT_RUN heavy.lock: sin lock tras ${HEAVY_LOCK_TIMEOUT:-1800}s"; exit 2; }

cleanup() { docker rm -f "$PG_NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT
say() { printf '%s\n' "$*" | tee -a "$RESULT"; }

[ -f "$FIXTURE" ] || { echo "NOT_RUN fixture: no existe $FIXTURE"; exit 2; }
git -C "$REPO" rev-parse -q --verify "$TAG^{commit}" >/dev/null || { echo "NOT_RUN baseline: no existe el tag $TAG"; exit 2; }
git -C "$REPO" rev-parse -q --verify "$CAND_REF^{commit}" >/dev/null || { echo "NOT_RUN candidato: no existe $CAND_REF"; exit 2; }

# ---------- fuentes por git archive (el repo no se edita) ----------
SRC_base="$OUT/src-base"; SRC_cand="$OUT/src-cand"
mkdir -p "$SRC_base" "$SRC_cand"
git -C "$REPO" archive "$TAG" | tar -x -C "$SRC_base"
git -C "$REPO" archive "$CAND_REF" | tar -x -C "$SRC_cand"
say "baseline=$TAG ($(git -C "$REPO" rev-parse --short "$TAG^{commit}")) candidato=$CAND_REF ($(git -C "$REPO" rev-parse --short "$CAND_REF")) run=$RUN_ID"
say "fixture sha256=$(sha256sum "$FIXTURE" | cut -d' ' -f1)"
lock_base="$(git -C "$REPO" show "$TAG:composer.lock" | sha256sum | cut -d' ' -f1)"
lock_cand="$(git -C "$REPO" show "$CAND_REF:composer.lock" | sha256sum | cut -d' ' -f1)"
[ "$lock_base" = "$lock_cand" ] && say "composer.lock identico entre baseline y candidato" || say "composer.lock DISTINTO (vendor no comparable)"

# Patrones de divergencia intencional (sin comentarios ni lineas vacias)
grep -v -e '^#' -e '^[[:space:]]*$' "$here/INTENCIONAL.txt" > "$WL" 2>/dev/null || : > "$WL"

# ---------- Postgres propio ----------
docker run -d --name "$PG_NAME" -p "127.0.0.1:$PG_PORT:5432" -e POSTGRES_PASSWORD=postgres -e POSTGRES_HOST_AUTH_METHOD=trust "$PG_IMAGE" >/dev/null \
  || { say "NOT_RUN postgres: docker run fallo ($PG_IMAGE en 127.0.0.1:$PG_PORT)"; exit 2; }
ready=0
for _ in $(seq 1 300); do
  if docker exec "$PG_NAME" pg_isready -h 127.0.0.1 -U postgres -q 2>/dev/null; then ready=1; break; fi
done
[ "$ready" = 1 ] || { say "NOT_RUN postgres: no arranco $PG_NAME por TCP"; exit 2; }
say "postgres $PG_NAME ($PG_IMAGE) en 127.0.0.1:$PG_PORT"

pgx() { docker exec -i "$PG_NAME" psql -X -q -U postgres -d "$CUR_DB" -v ON_ERROR_STOP=1 "$@"; }
pgq() { docker exec "$PG_NAME" psql -X -At -U postgres -d "$CUR_DB" -c "$1"; }

reset_db() { # reset_db <db>
  CUR_DB="$1"
  docker exec "$PG_NAME" psql -X -q -U postgres -d postgres -v ON_ERROR_STOP=1 \
    -c "DROP DATABASE IF EXISTS $1 WITH (FORCE)" -c "CREATE DATABASE $1" >/dev/null
}

apply_ddl() { # apply_ddl <raiz> <dir>
  local ddl="$1/php/modelo/ddl" f
  # DDL del instalador en ISO-8859-1 (pgsql_t01 con 'programaci\xf3n'): cliente LATIN1
  for f in "$ddl"/pgsql_a*.sql "$ddl"/pgsql_t*.sql; do
    docker exec -i -e PGCLIENTENCODING=LATIN1 "$PG_NAME" psql -X -q -U postgres -d "$CUR_DB" -v ON_ERROR_STOP=1 \
      < "$f" >/dev/null 2>>"$2/ddl.err" || { say "  FALLA DDL $(basename "$f")"; return 1; }
    echo "$(basename "$f")" >> "$2/ddl.orden"
  done
}

# fingerprint <dir> <schema>: secciones "# ..." sobre la DB CUR_DB; salida etiquetada tagged.txt
fingerprint() {
  local d="$1" s="$2"
  docker exec "$PG_NAME" pg_dump -s --schema="$s" --no-owner --no-privileges -U postgres "$CUR_DB" \
    | grep -v -e '^-- Dumped' -e '^-- Started on' -e '^\\restrict' -e '^\\unrestrict' > "$d/schema.raw"
  {
    echo "# schema (pg_dump -s normalizado)"; cat "$d/schema.raw"
    echo "# datos: conteo y md5 por tabla sin columnas timestamp (orden canonico)"
    # Las columnas timestamp (creacion/validez DEFAULT current_timestamp/now()) varian por instalacion:
    # se excluyen del md5 y se listan aparte en "# columnas timestamp excluidas" (no se ocultan).
    pgx -At <<SQL
select format('select %L, count(*), md5(coalesce(string_agg(j::text, chr(10) order by j::text), %L)) from (select to_jsonb(x) - %L::text[] as j from %I.%I x) z',
  t.table_schema||'.'||t.table_name, '',
  (select coalesce(array_agg(c.column_name::text), '{}'::text[])::text from information_schema.columns c
    where c.table_schema=t.table_schema and c.table_name=t.table_name
      and (c.data_type like 'timestamp%' or c.table_name||'.'||c.column_name in ('apex_usuario.clave'))),
  t.table_schema, t.table_name)
from information_schema.tables t where t.table_schema='$s' and t.table_type='BASE TABLE' order by 1 \gexec
SQL
    echo "# columnas excluidas del md5: timestamp (instalacion) y hash con sal aleatoria (toba_hash, random_bytes)"
    pgx -At -c "select 'ts:'||table_name||'.'||column_name from information_schema.columns where table_schema='$s' and (data_type like 'timestamp%' or table_name||'.'||column_name in ('apex_usuario.clave')) order by 1"
    echo "# secuencias"
    pgx -At -c "select sequencename, coalesce(last_value::text,'null'), start_value, increment_by, min_value, max_value, cache_size, cycle from pg_sequences where schemaname='$s' order by 1"
    echo "# permisos (relacl)"
    pgx -At -c "select c.relname, coalesce(c.relacl::text,'') from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='$s' and c.relkind in ('r','S','v') order by 1"
    echo "# indices y constraints"
    pgx -At -c "select indexname||' '||indexdef from pg_indexes where schemaname='$s' order by 1"
    pgx -At -c "select conrelid::regclass||' '||conname||' '||pg_get_constraintdef(oid) from pg_constraint where connamespace='$s'::regnamespace order by 1"
  } > "$d/fp.txt"
  awk '/^# /{sec=$0} {print sec "\t" $0}' "$d/fp.txt" > "$d/tagged.txt"
  {
    printf 'tablas=%s ' "$(pgq "select count(*) from information_schema.tables where table_schema='$s' and table_type='BASE TABLE'")"
    printf 'columnas=%s ' "$(pgq "select count(*) from information_schema.columns where table_schema='$s'")"
    printf 'indices=%s ' "$(pgq "select count(*) from pg_indexes where schemaname='$s'")"
    printf 'constraints=%s ' "$(pgq "select count(*) from pg_constraint where connamespace='$s'::regnamespace")"
    printf 'secuencias=%s ' "$(pgq "select count(*) from pg_sequences where schemaname='$s'")"
    awk -v s="$s" 'index($0, s".")==1 {n++; split($0, a, "|"); r+=a[2]} END{printf "tablas_md5=%d filas=%d", n+0, r+0}' "$d/fp.txt"
    echo
  } > "$d/conteos.txt"
}

# classify <nombre> <dirbase> <dircand>: diferencial etiquetado y veredicto por fase
classify() {
  local nombre="$1" b="$2/tagged.txt" c="$3/tagged.txt" n_dist n_int=0 n_reg=0 line content verdict
  diff "$b" "$c" > "$OUT/diff-$nombre.txt" || true
  n_dist="$(grep -c '^[<>]' "$OUT/diff-$nombre.txt" || true)"
  while IFS= read -r line; do
    case "$line" in '<'*|'>'*) ;; *) continue;; esac
    content="${line:2}"
    if [ -s "$WL" ] && grep -q -E -f "$WL" <<<"$content"; then n_int=$((n_int+1)); else n_reg=$((n_reg+1)); fi
  done < "$OUT/diff-$nombre.txt"
  say "  [$nombre] lineas_distintas=$n_dist intencionales=$n_int regresiones=$n_reg"
  awk -F'\t' '/^[<>]/{s=substr($1,3); n[s]++} END{for(k in n) printf "    seccion %s: %d\n", k, n[k]}' "$OUT/diff-$nombre.txt" | sort | tee -a "$RESULT"
  if [ "$n_dist" = 0 ]; then verdict=IDENTICO
  elif [ "$n_reg" = 0 ]; then verdict=DIVERGENCIA_INTENCIONAL
  else verdict=REGRESION; fi
  say "  VEREDICTO [$nombre]: $verdict"
  VERDICTS="${VERDICTS:-} $nombre=$verdict"
}

# ---------- fase A: DDL + fixture (esquema public) ----------
say "== fase A: DDL del instalador + fixture (public)"
rcA=0
for side in base cand; do
  d="$OUT/A-$side"; mkdir -p "$d"
  src_var="SRC_$side"; src="${!src_var}"
  reset_db "toba_sqldiff_a_$side"
  apply_ddl "$src" "$d" || { rcA=1; continue; }
  pgx < "$FIXTURE" >/dev/null 2>"$d/fixture.err" || { say "  FALLA fixture en A-$side"; rcA=1; continue; }
  fingerprint "$d" public
  say "  A-$side: fp=$(sha256sum "$d/fp.txt" | cut -d' ' -f1) ddl=$(wc -l < "$d/ddl.orden") archivos; $(cat "$d/conteos.txt")"
done
if [ "$rcA" = 0 ]; then classify A "$OUT/A-base" "$OUT/A-cand"; else say "  FASE A: FALLA (ver $OUT/A-*/ddl.err)"; VERDICTS="$VERDICTS A=FALLA"; fi

# ---------- fase B: instalador no interactivo (esquema desarrollo, metadatos apex_*) ----------
say "== fase B: instalador no interactivo + proyecto cargar toba_referencia (schema desarrollo)"
for side in base cand; do
  out="$OUT/B-$side"; mkdir -p "$out"
  src_var="SRC_$side"; src="${!src_var}"
  # vendor del worktree en solo lectura (composer.lock verificado arriba)
  printf 'postgres' > "$out/pgpass"; printf 'admin-sqldiff' > "$out/adminpass"
  db="sqldiff_b_$side"
  timeout 900 docker run --rm --network host -v "$src:/app" -v "$REPO/vendor:/app/vendor:ro" -v "$out:/artifacts" -w /app \
    -e TOBA_INSTALACION_DIR=/app/instalacion "$TOBA_IMG" \
    sh -c "php bin/toba instalacion instalar -d 1 -t 0 -n sqldiff -h 127.0.0.1 -p $PG_PORT -u postgres -b $db -c /artifacts/pgpass --usuario-admin admin -k /artifacts/adminpass --usuario-email-admin admin@example.invalid --alias-nucleo toba --schema-toba desarrollo --no-interactive" \
    </dev/null >"$out/01-instalar.log" 2>&1
  rc1=$?
  timeout 900 docker run --rm --network host -v "$src:/app" -v "$REPO/vendor:/app/vendor:ro" -v "$out:/artifacts" -w /app \
    -e TOBA_INSTALACION_DIR=/app/instalacion "$TOBA_IMG" \
    sh -c "php bin/toba proyecto cargar -p toba_referencia -i desarrollo" </dev/null >"$out/02-cargar-referencia.log" 2>&1
  rc2=$?
  say "  B-$side: instalar rc=$rc1 cargar rc=$rc2 (logs $out/01-instalar.log, $out/02-cargar-referencia.log)"
  # gate: sin ERROR en el log; los exit codes del instalador no son confiables por si solos (ver errores_contrato.sh)
  CUR_DB="$db"
  if grep -q 'ERROR' "$out/01-instalar.log" "$out/02-cargar-referencia.log" 2>/dev/null; then
    say "  B-$side: LOG_CON_ERROR (no se compara metadatos de este lado)"; B_FAIL=1; continue
  fi
  if [ "$(pgq "select count(*) from information_schema.tables where table_schema='desarrollo' and table_name='apex_proyecto'" 2>/dev/null)" != 1 ]; then
    say "  B-$side: SIN_APEX_PROYECTO"; B_FAIL=1; continue
  fi
  fingerprint "$out" desarrollo
  say "  B-$side: fp=$(sha256sum "$out/fp.txt" | cut -d' ' -f1); $(cat "$out/conteos.txt")"
  say "  B-$side: proyectos cargados=$(pgq "select string_agg(proyecto, ',') from desarrollo.apex_proyecto" 2>/dev/null || echo ?)"
done
if [ "${B_FAIL:-0}" = 0 ]; then classify B "$OUT/B-base" "$OUT/B-cand"; else say "  FASE B: NOT_RUN o FALLA (ver logs)"; VERDICTS="$VERDICTS B=NOT_RUN"; fi

# ---------- veredicto global ----------
say "== resumen:$VERDICTS"
regs=0; case "$VERDICTS" in *REGRESION*|*FALLA*) regs=1;; esac
say "salida: $OUT"
exit "$regs"
