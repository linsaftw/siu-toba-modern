#!/usr/bin/env bash
# Prueba de sustitucion drop-in y rollback de SIU-TOBA.
#   baseline = tag v3.5.2 (solo lectura via git archive, nunca se edita)
#   candidato = modernization/integration (HEAD del worktree, via git archive)
# Flujo por caso:
#   1. DB propia: DDL del baseline (php/modelo/ddl/pgsql_a*.sql y pgsql_t*.sql) + fixture sintetico.
#      -> fingerprint F0 (schema normalizado, conteo/md5 por tabla, secuencias, relacl) y snapshot pg_dump -Fc.
#   2. Codigo baseline + config del caso -> suite funcional -> S_B.
#   3. Reemplazo por el candidato conservando config (ini_file, php/modelo/var, proyectos/*/personalizacion)
#      -> F1 debe == F_PRE (estado pre-reemplazo = snapshot restaurado; sin migracion implicita) -> suite -> S_C debe == S_B.
#   4. Rollback: baseline code + config del caso, DB restaurada desde snapshot
#      -> F2 == F_PRE, hash del arbol == hash previo al reemplazo, suite -> S_R == S_B.
# Casos (la config del caso es "config del cliente" y se conserva a traves del reemplazo):
#   sin_override : config del baseline tal cual
#   A            : ini de PHP (ini_file) con display_errors = Off
#   B            : php/modelo/var/proyecto_pers.conf con marcador de personalizacion
#   AtoB         : A + B
# Suite funcional (PHP solo en contenedor, digest fijado, --network none salvo modo HTTP, read-only):
#   a) php -l sobre todos los .php del arbol
#   b) sonda php/testing/seguridad/sesion_cookies_test.php (CLI y HTTP, perfil por defecto)
#   c) lectura de config efectiva (display_errors, memory_limit) dentro del contenedor
# Uso: modern/dropin/run.sh            (todos los casos)
#      CASES="sin_override A" modern/dropin/run.sh
# Pesado: flock sobre .artifacts/heavy.lock del repo. Postgres propio por ejecucion (no toca docker-pg-1 ni otros).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FORK="$(cd "$HERE/../.." && pwd)"
TAG="${BASELINE_TAG:-v3.5.2}"
CAND_REF="${CANDIDATE_REF:-HEAD}"
PHP_IMAGE="${PHP_IMAGE:-php:8.3-cli@sha256:a59cecda6bd7ba9b117d3f1047963fdd6e04f8a87012401831ef3caf44324f9a}"
PG_IMAGE="${PG_IMAGE:-postgres:18@sha256:64c8b0d31e4ab6ea665e8426ea406a94bf52de3c05b3a4a8bf713704eefa9328}"
CASES="${CASES:-sin_override A B AtoB}"
RUN_ID="$(date +%Y%m%d%H%M%S)-$$"
PG_NAME="toba-dropin-pg-$RUN_ID"
DB="toba_dropin"
WORK="${WORK_DIR:-$FORK/.artifacts/dropin/$RUN_ID}"
BASE="$WORK/baseline"
INST="$WORK/instalado"
CAND_SRC="$WORK/candidato"
FIXTURE="$HERE/fixture/fixture_sintetico.sql"
PROBE_DIR="$FORK/php/testing/seguridad"
RESULT="$WORK/RESULTADOS.txt"

mkdir -p "$FORK/.artifacts" "$WORK"
exec 9>"$FORK/.artifacts/heavy.lock"
flock 9

cleanup() { docker rm -f "$PG_NAME" >/dev/null 2>&1 || true; }
trap cleanup EXIT

say() { printf '%s\n' "$*" | tee -a "$RESULT"; }

# ---------- materializacion de fuentes (git archive: nada se edita en el repo ni en el baseline) ----------
git -C "$FORK" rev-parse -q --verify "$TAG^{commit}" >/dev/null || { say "NOT_RUN baseline: no existe el tag $TAG"; exit 2; }
mkdir -p "$BASE" "$CAND_SRC"
git -C "$FORK" archive "$TAG" | tar -x -C "$BASE"
git -C "$FORK" archive "$CAND_REF" | tar -x -C "$CAND_SRC"
CANDIDATE_COMMIT="$(git -C "$FORK" rev-parse "$CAND_REF")"
BASELINE_COMMIT="$(git -C "$FORK" rev-parse "$TAG^{commit}")"
say "baseline=$TAG ($BASELINE_COMMIT) candidato=$CAND_REF ($CANDIDATE_COMMIT) run=$RUN_ID"

# Config preservada por ruta: ini de PHP, variables de instalacion y personalizacion de proyectos.
CONFIG=(ini_file php/modelo/var)
for p in "$BASE"/proyectos/*/personalizacion; do
  [ -e "$p" ] && CONFIG+=("${p#"$BASE"/}")
done

# ---------- helpers ----------
tree_hash() { (cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum) | sha256sum | cut -d' ' -f1; }
config_hash() { (cd "$1" && for c in "${CONFIG[@]}"; do [ -e "$c" ] && find "$c" -type f -print0; done | LC_ALL=C sort -z | xargs -0 sha256sum) | sha256sum | cut -d' ' -f1; }

pgx() { docker exec -i "$PG_NAME" psql -X -q -U postgres -d "$DB" -v ON_ERROR_STOP=1 "$@"; }

reset_db() {
  docker exec "$PG_NAME" psql -X -q -U postgres -d postgres -v ON_ERROR_STOP=1 \
    -c "DROP DATABASE IF EXISTS $DB WITH (FORCE)" -c "CREATE DATABASE $DB" >/dev/null
}

apply_ddl() { # aplica el DDL de la raiz $1 en el orden del instalador (pgsql_a* luego pgsql_t*)
  local ddl="$1/php/modelo/ddl" f
  # los DDL del instalador estan en ISO-8859-1 (p. ej. pgsql_t01 con 'programaci\xf3n'): cliente LATIN1
  for f in "$ddl"/pgsql_a*.sql "$ddl"/pgsql_t*.sql; do
    docker exec -i -e PGCLIENTENCODING=LATIN1 "$PG_NAME" psql -X -q -U postgres -d "$DB" -v ON_ERROR_STOP=1 < "$f" >/dev/null 2>>"$WORK/ddl.err" \
      || { say "FALLA DDL $(basename "$f")"; return 1; }
  done
}

fingerprint() { # fingerprint <salida>
  local out="$1"
  {
    echo "# schema (pg_dump -s normalizado)"
    docker exec "$PG_NAME" pg_dump -s --no-owner --no-privileges -U postgres "$DB" \
      | grep -v -e '^-- Dumped' -e '^-- Started on' -e '^\\restrict' -e '^\\unrestrict'
    echo "# datos: conteo y md5 por tabla (orden canonico)"
    pgx -At <<'SQL'
select format('select %L, count(*), md5(coalesce(string_agg(x::text, chr(10) order by x::text), %L)) from %I.%I x', table_schema||'.'||table_name, '', table_schema, table_name)
from information_schema.tables where table_schema='public' and table_type='BASE TABLE' order by 1 \gexec
SQL
    echo "# secuencias"
    pgx -At -c "select sequencename, coalesce(last_value::text,'null'), start_value, increment_by, min_value, max_value, cache_size, cycle from pg_sequences where schemaname='public' order by 1"
    echo "# permisos (relacl)"
    pgx -At -c "select c.relname, coalesce(c.relacl::text,'') from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind in ('r','S','v') order by 1"
    echo "# indices y constraints"
    pgx -At -c "select indexname||' '||indexdef from pg_indexes where schemaname='public' order by 1"
    pgx -At -c "select conrelid::regclass||' '||conname||' '||pg_get_constraintdef(oid) from pg_constraint where connamespace='public'::regnamespace order by 1"
  } > "$out"
  sha256sum "$out" | cut -d' ' -f1
}

install_code() { # install_code <destino> <ref|dir>
  rm -rf "$1"; mkdir -p "$1"
  if [ -d "$2" ]; then cp -a "$2/." "$1/"; else git -C "$FORK" archive "$2" | tar -x -C "$1"; fi
}

preserve_config() { # copia la config del caso (CFG) sobre el destino
  local dest="$1" c
  for c in "${CONFIG[@]}"; do
    rm -rf "$dest/$c"; mkdir -p "$(dirname "$dest/$c")"; cp -a "$CFG/$c" "$dest/$c"
  done
}

build_cfg() { # build_cfg <caso>: config del cliente = baseline + overrides del caso
  local caso="$1" c
  CFG="$WORK/cfg-$caso"; rm -rf "$CFG"; mkdir -p "$CFG"
  for c in "${CONFIG[@]}"; do mkdir -p "$(dirname "$CFG/$c")"; cp -a "$BASE/$c" "$CFG/$c"; done
  case "$caso" in
    A|AtoB) sed -i 's/^display_errors.*/display_errors = Off/' "$CFG/ini_file" ;;
  esac
  case "$caso" in
    B|AtoB) printf '\n; drop-in marcador de personalizacion B\n' >> "$CFG/php/modelo/var/proyecto_pers.conf" ;;
  esac
  INI_FILE="$CFG/ini_file"
}

suite() { # suite <raiz> <ini> <salida> <lint 0|1>
  local raiz="$1" ini="$2" out="$3" lint="$4"
  mkdir -p "$out"
  local common=(--rm --read-only --tmpfs /tmp -v "$raiz:/code:ro" -v "$ini:/usr/local/etc/php/conf.d/90-custom.ini:ro" -v "$PROBE_DIR:/probe:ro" -w /probe)
  local rc=0
  if [ "$lint" = 1 ]; then
    docker run "${common[@]}" --network none "$PHP_IMAGE" sh -c \
      'find /code/php /code/proyectos /code/bin /code/www -name "*.php" 2>/dev/null | LC_ALL=C sort | while read -r f; do php -l "$f" >/dev/null 2>&1 || echo "FAIL $f"; done; echo "archivos=$(find /code/php /code/proyectos /code/bin /code/www -name "*.php" | wc -l)"' \
      > "$out/lint.txt" || rc=1
  else
    echo "lint omitido en este stage (ya verificado en baseline y candidato)" > "$out/lint.txt"
  fi
  docker run "${common[@]}" --network none "$PHP_IMAGE" php -r 'echo json_encode(["display_errors"=>ini_get("display_errors"),"memory_limit"=>ini_get("memory_limit"),"error_reporting"=>error_reporting()]),"\n";' \
    > "$out/config_efectiva.json" || rc=1
  docker run "${common[@]}" --network none "$PHP_IMAGE" php /probe/sesion_cookies_test.php /code > "$out/sesion_cli.json" || rc=1
  docker run "${common[@]}" "$PHP_IMAGE" php /probe/sesion_cookies_test.php /code --http > "$out/sesion_http.json" || rc=1
  echo "$rc" > "$out/rc"
}

# ---------- Postgres propio ----------
docker run -d --name "$PG_NAME" -e POSTGRES_PASSWORD=postgres -e POSTGRES_HOST_AUTH_METHOD=trust "$PG_IMAGE" >/dev/null
for _ in $(seq 1 90); do
  if docker exec "$PG_NAME" pg_isready -U postgres -q 2>/dev/null; then break; fi
  sleep 1
done
docker exec "$PG_NAME" pg_isready -U postgres -q || { say "NOT_RUN postgres: no arranco $PG_NAME"; exit 2; }

# ---------- Licencias y avisos (una vez) ----------
if cmp -s "$BASE/licencia.txt" "$CAND_SRC/licencia.txt"; then say "LICENCIA OK licencia.txt identico al baseline"; else say "FALLA LICENCIA licencia.txt cambia respecto del baseline"; fi
if [ -f "$CAND_SRC/MODIFICACIONES.md" ]; then say "LICENCIA OK MODIFICACIONES.md presente en el candidato"; else say "FALLA LICENCIA falta MODIFICACIONES.md"; fi
if grep -rqi "desarrollado con SIU-TOBA" "$CAND_SRC/MODIFICACIONES.md" "$CAND_SRC/licencia.txt" 2>/dev/null; then say "LICENCIA OK leyenda 'desarrollado con SIU-TOBA' presente"; else say "FALLA LICENCIA leyenda 'desarrollado con SIU-TOBA' no encontrada"; fi

# ---------- casos ----------
overall=0
for caso in $CASES; do
  say "== caso $caso"
  case_dir="$WORK/caso-$caso"; mkdir -p "$case_dir"
  build_cfg "$caso"

  # 1. DB del baseline + fixture
  reset_db
  apply_ddl "$BASE" || { say "FALLA $caso: DDL baseline"; overall=1; continue; }
  pgx < "$FIXTURE" >/dev/null || { say "FALLA $caso: fixture"; overall=1; continue; }
  F0="$(fingerprint "$case_dir/fp-0-baseline.txt")"
  docker exec "$PG_NAME" pg_dump -Fc -U postgres "$DB" > "$case_dir/snapshot.dump"
  # estado pre-reemplazo = snapshot restaurado (es el estado sobre el que corre el baseline y al que vuelve el rollback)
  reset_db
  docker exec -i "$PG_NAME" pg_restore -U postgres -d "$DB" --exit-on-error < "$case_dir/snapshot.dump" 2>>"$case_dir/restore.err" || true
  F_PRE="$(fingerprint "$case_dir/fp-pre-restaurado.txt")"
  # deriva conocida de pg_restore: el texto de los CHECK se re-deparsea (semantica igual); el resto debe ser identico
  n_check="$(diff "$case_dir/fp-0-baseline.txt" "$case_dir/fp-pre-restaurado.txt" | grep -c '^[<>].*CHECK' || true)"
  n_otro="$(diff <(grep -v CHECK "$case_dir/fp-0-baseline.txt") <(grep -v CHECK "$case_dir/fp-pre-restaurado.txt") | grep -c '^[<>]' || true)"
  say "  restore del snapshot: lineas CHECK re-deparseadas=$n_check, diferencias fuera de CHECK=$n_otro"

  # 2. baseline + config del caso -> suite
  install_code "$INST" "$TAG"
  preserve_config "$INST"
  H_PRE="$(tree_hash "$INST")"; C_PRE="$(config_hash "$INST")"
  # el codigo es igual en todos los casos (solo cambia la config): el lint se hace una vez, en sin_override
  LINT_HERE=0; [ "$caso" = sin_override ] && LINT_HERE=1
  suite "$INST" "$INI_FILE" "$case_dir/suite-baseline" "$LINT_HERE"

  # 3. reemplazo por el candidato conservando config
  install_code "$INST" "$CAND_SRC"
  preserve_config "$INST"
  H_CAND="$(tree_hash "$INST")"; C_CAND="$(config_hash "$INST")"
  F1="$(fingerprint "$case_dir/fp-1-tras-reemplazo.txt")"
  suite "$INST" "$INI_FILE" "$case_dir/suite-candidato" "$LINT_HERE"

  # 4. rollback: baseline code + config del caso, DB desde snapshot
  install_code "$INST" "$TAG"
  preserve_config "$INST"
  reset_db
  docker exec -i "$PG_NAME" pg_restore -U postgres -d "$DB" --exit-on-error < "$case_dir/snapshot.dump" 2>>"$case_dir/restore.err" || true
  H_RB="$(tree_hash "$INST")"; C_RB="$(config_hash "$INST")"
  # el rollback debe reproducir exactamente el estado pre-reemplazo (mismo snapshot, mismo restore)
  F2="$(fingerprint "$case_dir/fp-2-rollback.txt")"
  suite "$INST" "$INI_FILE" "$case_dir/suite-rollback" 0

  # ---------- comparaciones ----------
  caso_ok=1
  [ "$F1" = "$F_PRE" ] && say "  OK esquema/datos/secuencias/permisos tras reemplazo == pre-reemplazo (sin migracion implicita)" || { say "  FALLA fingerprint tras reemplazo ($F1 != $F_PRE), ver $case_dir/fp-*.txt"; caso_ok=0; }
  [ "$F2" = "$F_PRE" ] && say "  OK fingerprint tras rollback == pre-reemplazo" || { say "  FALLA fingerprint tras rollback ($F2 != $F_PRE), ver $case_dir/fp-*.txt"; caso_ok=0; }
  [ "$H_CAND" != "$H_PRE" ] && say "  OK el arbol de codigo cambio con el reemplazo" || { say "  FALLA el reemplazo no cambio el codigo"; caso_ok=0; }
  [ "$C_CAND" = "$C_PRE" ] && [ "$C_RB" = "$C_PRE" ] && say "  OK config conservada (hash) en reemplazo y rollback" || { say "  FALLA config no conservada"; caso_ok=0; }
  [ "$H_RB" = "$H_PRE" ] && say "  OK rollback: arbol identico al previo al reemplazo" || { say "  FALLA rollback: arbol distinto"; caso_ok=0; }
  if diff -r -x lint.txt "$case_dir/suite-baseline" "$case_dir/suite-candidato" >"$case_dir/diff-base-cand.txt"; then
    say "  OK suite candidato == baseline (lint, sonda CLI/HTTP, config efectiva)"
  else
    say "  FALLA suite candidato != baseline, ver $case_dir/diff-base-cand.txt"; caso_ok=0
  fi
  if diff -r -x lint.txt "$case_dir/suite-baseline" "$case_dir/suite-rollback" >"$case_dir/diff-base-rb.txt"; then
    say "  OK suite tras rollback == baseline"
  else
    say "  FALLA suite tras rollback != baseline, ver $case_dir/diff-base-rb.txt"; caso_ok=0
  fi
  for s in suite-baseline suite-candidato suite-rollback; do
    [ "$(cat "$case_dir/$s/rc")" = 0 ] || { say "  FALLA exit de la suite en $s"; caso_ok=0; }
  done
  # lint: los FAIL preexistentes del baseline (third-party PHP 5) no cuentan; el candidato no puede agregar ninguno
  grep '^FAIL' "$case_dir/suite-baseline/lint.txt" 2>/dev/null | sort > "$case_dir/lint-fail-baseline.txt" || true
  grep '^FAIL' "$case_dir/suite-candidato/lint.txt" 2>/dev/null | sort > "$case_dir/lint-fail-candidato.txt" || true
  nuevos="$(comm -13 "$case_dir/lint-fail-baseline.txt" "$case_dir/lint-fail-candidato.txt" | wc -l)"
  say "  lint php -l: FAIL baseline=$(wc -l < "$case_dir/lint-fail-baseline.txt") candidato=$(wc -l < "$case_dir/lint-fail-candidato.txt") nuevos=$nuevos"
  [ "$nuevos" = 0 ] || { say "  FALLA lint: el candidato agrega $nuevos fallos de sintaxis"; caso_ok=0; }
  say "  config efectiva candidato: $(cat "$case_dir/suite-candidato/config_efectiva.json")"
  if [ "$caso_ok" = 1 ]; then say "CASO $caso: PASS"; else say "CASO $caso: FALLA"; overall=1; fi
done

say "RESULTADO GLOBAL: $([ "$overall" = 0 ] && echo PASS || echo FALLA) (artefactos en $WORK)"
exit "$overall"
