#!/usr/bin/env bash
# Ejecuta UN lado del diferencial de punta a punta (instalacion, fixtures, HTTP, CLI, unit, BD).
# Uso: side.sh <etiqueta> <ref-git> <salida>
#  - El arbol se obtiene con `git archive <ref>` en una copia de trabajo: no toca worktrees ni el arbol sucio.
#  - Recursos Docker propios: contenedores siu-diff-<etiqueta>-{pg,web}. Nunca se tocan otros contenedores.
#  - Variables: DIFF_PG_PORT (7533), DIFF_WEB_PORT (8099), DIFF_WORK (dir de copias, fuera del repo).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
LABEL="${1:?etiqueta}"; REF="${2:?ref git}"; OUT="${3:?directorio de salida}"
RUNNER_IMAGE="${DIFF_RUNNER_IMAGE:-siu-toba-diff-runner:1}"
PG_IMAGE="postgres@sha256:64c8b0d31e4ab6ea665e8426ea406a94bf52de3c05b3a4a8bf713704eefa9328"
PG_PORT="${DIFF_PG_PORT:-7533}"
WEB_PORT="${DIFF_WEB_PORT:-8099}"
WORK="${DIFF_WORK:-/run/media/linsaftw/SDD/work/siu-diff-runs}/$LABEL"
SRC="$WORK/src"
PG="siu-diff-$LABEL-pg"
WEB="siu-diff-$LABEL-web"
DB=toba_trunk

step() { echo "== $*" | tee -a "$OUT/SUMMARY.txt"; }
fail() { echo "FALLO: $*" | tee -a "$OUT/SUMMARY.txt"; cleanup; exit 3; }
cleanup() {
  docker rm -f "$WEB" >/dev/null 2>&1
  docker rm -f "$PG" >/dev/null 2>&1
}
trap cleanup EXIT

# Los contenedores corren como root: el arbol de trabajo puede tener archivos de root. Se limpia con un contenedor efimero.
if [ -d "$WORK" ]; then
  docker run --rm -v "$WORK:/w" alpine sh -c 'rm -rf /w/src /w/pgpass /w/adminpass /w/cookies.txt' >/dev/null 2>&1
fi
rm -rf "$WORK" "$OUT"
mkdir -p "$SRC" "$OUT/raw/http" "$OUT/raw/cli" "$OUT/raw/unit" "$OUT/raw/db/pre" "$OUT/raw/db/post"
: > "$OUT/SUMMARY.txt"

step "ref: $REF"
COMMIT="$(git -C "$REPO" rev-parse --verify "$REF^{commit}" 2>/dev/null)" || fail "ref no resuelve: $REF"
echo "commit=$COMMIT" >> "$OUT/SUMMARY.txt"
git -C "$REPO" archive "$COMMIT" | tar -x -C "$SRC" || fail "git archive"

step "parches de compatibilidad PHP 8.3 (modern/COMPAT-HARNESS.md), mismos en ambos lados"
for pf in "$HERE"/compat/*.patch; do
  pn="$(basename "$pf")"
  if (cd "$SRC" && patch -p1 -N -s --dry-run < "$pf") >/dev/null 2>&1; then
    (cd "$SRC" && patch -p1 -N -s < "$pf") && echo "compat $pn: aplicado" >> "$OUT/SUMMARY.txt"
  else
    echo "compat $pn: NO aplicable al ref (revisar COMPAT-HARNESS.md)" >> "$OUT/SUMMARY.txt"
  fi
done

step "imagen runner"
docker image inspect "$RUNNER_IMAGE" >/dev/null 2>&1 || \
  docker build -t "$RUNNER_IMAGE" "$HERE/../docker/toba-3.5.2" >"$OUT/01-build.log" 2>&1 || fail "build runner"

step "PostgreSQL propio ($PG, puerto $PG_PORT)"
docker rm -f "$PG" >/dev/null 2>&1
docker run -d --name "$PG" -p "127.0.0.1:$PG_PORT:5432" \
  -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB="$DB" "$PG_IMAGE" >/dev/null || fail "pg run"
ready=0
for _ in $(seq 1 90); do
  if docker exec "$PG" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then ready=1; break; fi
  sleep 1
done
[ "$ready" = 1 ] || fail "pg no listo"
printf 'postgres' > "$WORK/pgpass"; printf 'admin-diff' > "$WORK/adminpass"

RUN=(docker run --rm --network host -v "$SRC:/app" -v "$WORK:/work" -w /app
     -e TOBA_INSTALACION_DIR=/app/instalacion "$RUNNER_IMAGE")

step "composer install (composer.lock del lado)"
"${RUN[@]}" composer install --prefer-dist --no-scripts --no-interaction >"$OUT/03-composer.log" 2>&1
echo "composer rc=$?" >> "$OUT/SUMMARY.txt"

step "instalacion toba (fixtures comunes)"
"${RUN[@]}" sh -c "rm -rf instalacion entorno_toba.env; php bin/toba instalacion instalar -d 1 -t 0 -n diff -h 127.0.0.1 -p $PG_PORT -u postgres -b $DB -c /work/pgpass --alias-nucleo toba --schema-toba desarrollo --usuario-admin admin -k /work/adminpass --usuario-email-admin diff@example.invalid" >"$OUT/06-install.log" 2>&1
echo "instalar rc=$?" >> "$OUT/SUMMARY.txt"
"${RUN[@]}" sh -c 'php bin/toba proyecto cargar -p toba_testing -i desarrollo -a 1' >"$OUT/06b-cargar-testing.log" 2>&1
echo "cargar toba_testing rc=$?" >> "$OUT/SUMMARY.txt"
"${RUN[@]}" sh -c 'php bin/toba proyecto cargar -p toba_referencia -i desarrollo -a 1' >"$OUT/06c-cargar-referencia.log" 2>&1
echo "cargar toba_referencia rc=$?" >> "$OUT/SUMMARY.txt"

dump_db() { # $1 = fase (pre|post)
  local dir="$OUT/raw/db/$1"
  docker exec -e PGPASSWORD=postgres "$PG" pg_dump -h 127.0.0.1 -U postgres --schema-only "$DB" > "$dir/schema.sql" 2>"$dir/schema.err"
  docker exec -e PGPASSWORD=postgres "$PG" psql -h 127.0.0.1 -U postgres -d "$DB" -At \
    -c "SELECT tablename FROM pg_tables WHERE schemaname='public' AND tablename LIKE 'apex\_%' ORDER BY 1" > "$dir/tablas.txt" 2>/dev/null
  : > "$dir/filas.txt"
  while read -r t; do
    [ -z "$t" ] && continue
    echo "## $t" >> "$dir/filas.txt"
    docker exec -e PGPASSWORD=postgres "$PG" psql -h 127.0.0.1 -U postgres -d "$DB" -At \
      -c "SELECT row_to_json(x)::text FROM \"$t\" x ORDER BY 1" >> "$dir/filas.txt" 2>/dev/null
  done < "$dir/tablas.txt"
}
step "BD: estado antes de la bateria"
dump_db pre

step "servidor web PHP (php -S, mismo arbol) en 127.0.0.1:$WEB_PORT"
docker rm -f "$WEB" >/dev/null 2>&1
# Equivalente a 'SetEnv' de Apache: php -S no expone las variables de entorno en $_SERVER, asi que se preponen.
cat > "$WORK/setenv-prepend.php" <<'PHP'
<?php
$_SERVER['TOBA_DIR'] = getenv('TOBA_DIR') ?: null;
$_SERVER['TOBA_INSTANCIA'] = getenv('TOBA_INSTANCIA') ?: null;
$_SERVER['TOBA_INSTALACION_DIR'] = getenv('TOBA_INSTALACION_DIR') ?: null;
PHP
docker run -d --name "$WEB" --network host -v "$SRC:/app" -v "$WORK:/work" -w /app \
  -e TOBA_INSTALACION_DIR=/app/instalacion -e TOBA_DIR=/app -e TOBA_INSTANCIA=desarrollo \
  "$RUNNER_IMAGE" php -d auto_prepend_file=/work/setenv-prepend.php -S "127.0.0.1:$WEB_PORT" -t /app >/dev/null || fail "web run"
up=0
for _ in $(seq 1 60); do
  if curl -s -o /dev/null -H "Host: localhost:$WEB_PORT" "http://127.0.0.1:$WEB_PORT/" 2>/dev/null; then up=1; break; fi
  sleep 1
done
[ "$up" = 1 ] || fail "web no responde"

step "HTTP: bateria fija (battery/http.tsv), cookies en un frasco compartido"
JAR="$WORK/cookies.txt"; : > "$JAR"
while IFS=$'\t' read -r id method path data; do
  [[ -z "$id" || "$id" == \#* ]] && continue
  args=(-sS --max-time 60 -o "$OUT/raw/http/$id.body" -D "$OUT/raw/http/$id.headers"
        -b "$JAR" -c "$JAR" -H "Host: localhost:$WEB_PORT" -X "$method")
  if [ "$data" != "-" ]; then args+=(-H 'Content-Type: application/x-www-form-urlencoded' --data "$data"); fi
  curl "${args[@]}" "http://127.0.0.1:$WEB_PORT$path" 2>"$OUT/raw/http/$id.curlerr"
  echo $? > "$OUT/raw/http/$id.curlrc"
done < "${HTTP_TSV:-$HERE/battery/http.tsv}"
echo "http: $(ls "$OUT/raw/http" | grep -c '\.headers$') peticiones" >> "$OUT/SUMMARY.txt"

step "CLI: bateria fija (battery/cli.tsv, 11 grupos de comandos)"
while IFS=$'\t' read -r id args; do
  [[ -z "$id" || "$id" == \#* ]] && continue
  # shellcheck disable=SC2086
  "${RUN[@]}" sh -c "php bin/toba $args" >"$OUT/raw/cli/$id.stdout" 2>"$OUT/raw/cli/$id.stderr" </dev/null
  echo $? > "$OUT/raw/cli/$id.exit"
done < "${CLI_TSV:-$HERE/battery/cli.tsv}"

step "unit: toba test automaticos por categoria"
while read -r cat; do
  [ -z "$cat" ] && continue
  "${RUN[@]}" sh -c "php bin/toba test automaticos -p toba_testing -i desarrollo -c $cat" \
    >"$OUT/raw/unit/$cat.log" 2>&1 </dev/null
  echo $? > "$OUT/raw/unit/$cat.exit"
done < "${UNIT_TXT:-$HERE/battery/unit.txt}"

step "BD: estado despues de la bateria"
dump_db post

step "normalizacion (normalize.sh) -> norm/"
find "$OUT/raw" -type f | while read -r f; do
  rel="${f#"$OUT/raw/"}"
  if [[ "$f" == *.exit || "$f" == *.curlrc ]]; then cp "$f" "$OUT/norm/$rel" 2>/dev/null || { mkdir -p "$(dirname "$OUT/norm/$rel")"; cp "$f" "$OUT/norm/$rel"; }; continue; fi
  "$HERE/normalize.sh" "$f" "$OUT/norm/$rel" "$WEB_PORT"
done
echo "commit=$COMMIT fin" >> "$OUT/SUMMARY.txt"
step "fin lado $LABEL"
