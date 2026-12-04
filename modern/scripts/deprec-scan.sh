#!/usr/bin/env bash
# Mide deprecaciones y warnings PHP 8.3 bajo error_reporting=E_ALL en php/ (excluye 3ros/ y vendor/).
# Dos mediciones, ambas dentro de php:8.3-cli fijado por digest (sin php en el host):
#   LINT: php -l sobre cada .php (errores de compilacion: ${var}, parametros opcionales, etc.)
#   LOAD: carga todas las clases del mapa toba_autoload (php/modern/deprec-load.php) y cuenta eventos.
# Uso: deprec-scan.sh <raiz-del-arbol> <etiqueta> [directorio-salida] [prefijos-load]
#   ej.: deprec-scan.sh /ruta/worktree base /tmp/x nucleo/,modelo/
# Salida: <dir>/<etiqueta>.txt con todas las lineas y resumen en stdout.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE="$(cd "${1:?raiz del arbol}" && pwd)"
LABEL="${2:?etiqueta}"
OUTDIR="${3:-$TREE/.artifacts/deprec}"
PREF="${4:-}"
PHP_IMAGE="${DEPREC_PHP_IMAGE:-php@sha256:a59cecda6bd7ba9b117d3f1047963fdd6e04f8a87012401831ef3caf44324f9a}"
mkdir -p "$OUTDIR"
OUT="$OUTDIR/$LABEL.txt"
: > "$OUT"
docker run --rm --network none \
  -v "$TREE/php:/src:ro" \
  -v "$HERE:/scripts:ro" \
  "$PHP_IMAGE" sh -c '
    cd /src || exit 9
    find . -name "*.php" -not -path "./3ros/*" -not -path "*/vendor/*" | sort | while read -r f; do
      php -d error_reporting=E_ALL -d display_errors=1 -d log_errors=0 -l "$f" 2>&1 |
        grep -E "^(Deprecated|Warning|Fatal|Parse error):" |
        while IFS= read -r m; do
          t="${m%%:*}"; rest="${m#*: }"
          echo "LINT|$t|$f|${rest##* on line }|${rest% on line *}"
        done
    done
    php -d error_reporting=E_ALL /scripts/deprec-load.php /src "'"$PREF"'" 2>&1
    php -d error_reporting=E_ALL /scripts/deprec-dynprop.php /src "'"$PREF"'" 2>&1
  ' > "$OUT" 2>&1
rc=$?
LINT_D=$(grep -c '^LINT|Deprecated|' "$OUT")
LINT_W=$(grep -c '^LINT|Warning|' "$OUT")
LOAD_D=$(grep "^EVT|Deprecated|" "$OUT" | grep -vc "^EVT|Deprecated|\(3ros\|vendor\)/")
LOAD_W=$(grep "^EVT|Warning|" "$OUT" | grep -vc "^EVT|Warning|\(3ros\|vendor\)/")
FATAL=$(grep -c "^LINT|Fatal\|^LINT|Parse\|^FATAL|" "$OUT")
DYN=$(grep -c "^DYN|" "$OUT")
echo "etiqueta=$LABEL rc=$rc lint_deprecated=$LINT_D lint_warning=$LINT_W load_deprecated=$LOAD_D load_warning=$LOAD_W total=$((LINT_D+LINT_W+LOAD_D+LOAD_W)) dyn_prop_candidatos=$DYN fatal_parse_o_carga=$FATAL"
grep '^LOADSUM' "$OUT"
echo "detalle: $OUT"
