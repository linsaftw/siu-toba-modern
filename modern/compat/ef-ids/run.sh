#!/usr/bin/env bash
# Corre EfIdGenerationTest.php en un contenedor PHP con digest fijado, sin red y con montajes de solo lectura.
# Uso: modern/compat/ef-ids/run.sh            (3.5.2 = raiz del fork; 3.4.3 = worktree si existe)
# Pesado: serializado con flock sobre .artifacts/heavy.lock del fork (no escribe fuera del repo).
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FORK="$(cd "$HERE/../../.." && pwd)"
PHP_IMAGE="${PHP_IMAGE:-php:8.3-cli@sha256:a59cecda6bd7ba9b117d3f1047963fdd6e04f8a87012401831ef3caf44324f9a}"
WT_343="${TOBA_343_ROOT:-$FORK/../siu-toba-worktrees/v3.4.3}"
mkdir -p "$FORK/.artifacts"

run_one() {  # run_one <etiqueta> <raiz-toba>
  local label="$1" root="$2"
  if [ ! -f "$root/php/nucleo/componentes/interface/toba_ei.php" ]; then
    echo "NOT_RUN $label: no existe $root/php/nucleo/componentes/interface/toba_ei.php"; return 2
  fi
  exec 9>"$FORK/.artifacts/heavy.lock"; flock 9
  docker run --rm --network none --read-only \
    -v "$HERE:/test:ro" -v "$root:/toba:ro" \
    -e TOBA_ROOT=/toba -e TOBA_LABEL="$label" \
    "$PHP_IMAGE" php /test/EfIdGenerationTest.php
}

rc=0
run_one "toba-3.5.2(fork)" "$FORK" || rc=$?
run_one "toba-3.4.3(worktree)" "$(cd "$WT_343" 2>/dev/null && pwd || echo "$WT_343")" || rc=$((rc | $?))
exit "$rc"
