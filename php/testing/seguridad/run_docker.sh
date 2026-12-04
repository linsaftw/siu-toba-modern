#!/usr/bin/env bash
# Prueba diferencial Area 3 (seguridad y sesiones): baseline (tag v3.5.2) contra fork, ejecutados en php:8.3-cli.
# Uso: php/testing/seguridad/run_docker.sh [directorio_de_trabajo]
# Compara la salida normalizada de sesion_cookies_test.php en:
#   1. CLI, perfil por defecto del fork           -> debe diferir solo en los atributos de cookie endurecidos
#   2. CLI, perfil de compatibilidad                -> identico al baseline
#   3. HTTP real (php -S), HTTP y HTTPS, por defecto -> cabeceras Set-Cookie endurecidas
#   4. HTTP real, perfil de compatibilidad          -> identico al baseline
set -euo pipefail

FORK="$(cd "$(dirname "$0")/../../.." && pwd)"
TAG="${BASELINE_TAG:-v3.5.2}"
IMG="php:8.3-cli@sha256:a59cecda6bd7ba9b117d3f1047963fdd6e04f8a87012401831ef3caf44324f9a"
WORK="${1:-${WORK_DIR:-$(mktemp -d)}}"
BASE="$WORK/baseline"
rm -rf "$BASE"
mkdir -p "$BASE"
git -C "$FORK" archive "$TAG" php/nucleo/lib/session_handlers | tar -x -C "$BASE"

# Perfil de compatibilidad: valores que equivalen al php.ini por defecto (sin HttpOnly forzado, sin SameSite, sin Secure).
COMPAT=(-e TOBA_SESSION_COOKIE_HTTPONLY=0 -e TOBA_SESSION_COOKIE_SAMESITE= -e TOBA_SESSION_COOKIE_SECURE=0)

run() { # $1 = raiz montada, $2 = modo (vacio o --http), resto = -e extra
  local raiz="$1" modo="$2"; shift 2
  docker run --rm "$@" -v "$raiz:/code:ro" -v "$FORK/php/testing/seguridad:/probe:ro" -w /probe "$IMG" \
    php /probe/sesion_cookies_test.php /code $modo
}

mkdir -p "$WORK/out"
echo "== php -l sobre los archivos tocados (fork)"
for archivo in php/nucleo/lib/session_handlers/toba_session_handler.php php/nucleo/lib/toba_firma_digital.php php/testing/seguridad/sesion_cookies_test.php php/testing/seguridad/cookie_probe_router.php; do
  docker run --rm -v "$FORK:/code:ro" -w /code "$IMG" php -l "$archivo" >/dev/null || { echo "FALLA php -l $archivo"; exit 1; }
done
echo "OK php -l"
run "$BASE" "" > "$WORK/out/cli.baseline.json"
run "$FORK" "" > "$WORK/out/cli.fork-default.json"
run "$FORK" "" "${COMPAT[@]}" > "$WORK/out/cli.fork-compat.json"
run "$BASE" "--http" > "$WORK/out/http.baseline.json"
run "$FORK" "--http" > "$WORK/out/http.fork-default.json"
run "$FORK" "--http" "${COMPAT[@]}" > "$WORK/out/http.fork-compat.json"

status=0
echo "== Perfil de compatibilidad (fork con env vacias) vs baseline: debe ser identico"
for par in cli http; do
  if diff -u "$WORK/out/$par.baseline.json" "$WORK/out/$par.fork-compat.json"; then
    echo "OK $par compat == baseline"
  else
    echo "FALLA $par compat != baseline"; status=1
  fi
done
echo "== Perfil por defecto (fork): la cabecera Set-Cookie debe llevar HttpOnly y SameSite=Lax; Secure solo en HTTPS"
if grep -q 'Set-Cookie: TOBASESION=<ID>; path=/; HttpOnly; SameSite=Lax"' "$WORK/out/http.fork-default.json" \
  && grep -q 'Set-Cookie: TOBASESION=<ID>; path=/; secure; HttpOnly; SameSite=Lax"' "$WORK/out/http.fork-default.json"; then
  echo "OK cabeceras endurecidas (HTTP y HTTPS)"
else
  echo "FALLA cabeceras endurecidas no encontradas"; status=1
fi
echo "== Perfil por defecto (fork) vs baseline: diferencias esperadas (hardening documentado)"
for par in cli http; do
  diff -u "$WORK/out/$par.baseline.json" "$WORK/out/$par.fork-default.json" || true
done
echo "Salida en $WORK/out"
exit $status
