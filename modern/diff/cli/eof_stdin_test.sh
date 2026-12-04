#!/usr/bin/env bash
# Prueba de regresion: los dialogos de consola no deben girar en CPU al llegar a EOF de stdin.
# Uso: eof_stdin_test.sh <arbol> [comando...]
#   Ejecuta `php bin/toba instalacion instalar` con stdin en /dev/null dentro de php:8.3-cli (o DIFF_PHP_IMAGE)
#   y exige: termina (no timeout), exit 1 y el mensaje de EOF en stderr.
#   Con el baseline (v3.5.2) el mismo caso debe agotar el timeout (bucle infinito): se informa como referencia.
set -euo pipefail
tree="$(cd "$1" && pwd)"
image="${DIFF_PHP_IMAGE:-php:8.3-cli}"
limite="${EOF_TIMEOUT_SEG:-60}"
work="$(mktemp -d "${TMPDIR:-/tmp}/toba-eof.XXXXXX")"
name="toba-eof-$$"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
mkdir -p "$work/src"
tar --exclude=./.git --exclude=./.artifacts --exclude=./.composer-cache -C "$tree" -cf - . | tar -C "$work/src" -xf -
# El launcher hace die() (exit 0) sin vendor/autoload.php: sin vendor la prueba no mide nada.
# EOF_VENDOR_SRC = vendor/ de un arbol con el mismo composer.lock (sha256 igual).
if [ ! -f "$work/src/vendor/autoload.php" ]; then
	if [ -n "${EOF_VENDOR_SRC:-}" ] && [ -f "$EOF_VENDOR_SRC/autoload.php" ]; then
		cp -a "$EOF_VENDOR_SRC" "$work/src/vendor"
	else
		echo "EOF_STDIN: NOT_RUN falta vendor/autoload.php (definir EOF_VENDOR_SRC con vendor de igual composer.lock)"
		exit 6
	fi
fi

set +e
start=$(date +%s)
timeout --signal=KILL "$limite" docker run --rm --name "$name" --network none \
	--user "$(id -u):$(id -g)" -e HOME=/tmp \
	-v "$work/src:/src" -w /src "$image" \
	php bin/toba instalacion instalar </dev/null >"$work/out.txt" 2>"$work/err.txt"
rc=$?
set -e
dur=$(( $(date +%s) - start ))
docker rm -f "$name" >/dev/null 2>&1 || true

if [ "$rc" -eq 137 ] || [ "$rc" -eq 124 ]; then
	echo "EOF_STDIN: TIMEOUT tras ${dur}s (bucle en EOF)"
	exit 3
fi
if [ "$rc" -ne 1 ]; then
	echo "EOF_STDIN: exit inesperado $rc tras ${dur}s"
	exit 4
fi
if ! grep -q 'Entrada estandar finalizada (EOF)' "$work/err.txt"; then
	echo "EOF_STDIN: falta el mensaje de EOF en stderr"
	exit 5
fi
echo "EOF_STDIN: PASS exit=1 tras ${dur}s"
