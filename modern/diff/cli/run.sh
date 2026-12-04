#!/usr/bin/env bash
# Diferencial de la CLI bin/toba: ejecuta cada caso de cases.tsv dentro de php:8.3-cli.
# Uso: run.sh <arbol> <salida>
# El arbol se copia a un directorio de trabajo temporal para que los logs de la CLI
# no ensucien el arbol fuente. Salida: <salida>/<id>.stdout|.stderr|.exit normalizados.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tree="$(cd "$1" && pwd)"
out="$2"
image="${DIFF_PHP_IMAGE:-php:8.3-cli}"
work="$(mktemp -d "${TMPDIR:-/tmp}/toba-cli-diff.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$out" "$work/src"
tar --exclude=./.git --exclude=./.composer-cache -C "$tree" -cf - . | tar -C "$work/src" -xf -
# Sin vendor/autoload.php el launcher hace die() con exit 0 en TODOS los casos: la bateria
# no mediria nada. VENDOR_SRC aporta vendor/ de un arbol con el mismo composer.lock (sha256 igual).
if [ ! -f "$work/src/vendor/autoload.php" ]; then
	if [ -n "${VENDOR_SRC:-}" ] && [ -f "$VENDOR_SRC/autoload.php" ] &&
		[ "$(sha256sum "$tree/composer.lock" | cut -d' ' -f1)" = "$(sha256sum "$(dirname "$VENDOR_SRC")/composer.lock" | cut -d' ' -f1)" ]; then
		cp -a "$VENDOR_SRC" "$work/src/vendor"
	else
		echo "CLI_DIFF: NOT_RUN falta vendor/autoload.php (VENDOR_SRC con composer.lock igual)" >&2
		exit 6
	fi
fi

while IFS=$'\t' read -r -a fields; do
	id="${fields[0]}"
	args=("${fields[@]:1}")
	# Los casos sin argumentos ni tabulador dan un campo vacio: se usa lista vacia.
	if [ "${#args[@]}" -eq 1 ] && [ -z "${args[0]}" ]; then args=(); fi
	set +e
	docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp \
		-v "$work/src:/src" -w /src "$image" \
		php bin/toba "${args[@]}" >"$out/$id.stdout" 2>"$out/$id.stderr" </dev/null
	echo $? >"$out/$id.exit"
	set -e
	for f in stdout stderr; do
		sed -i -e "s#$work/src#<ROOT>#g" -e 's#/src#<ROOT>#g' \
			-e 's/TIEMPO: [0-9,.]* segundos/TIEMPO: <N> segundos/g' "$out/$id.$f"
	done
done < "$here/cases.tsv"
vacios=$(grep -l "No se encuentra la carpeta de Toba" "$out"/*.stderr 2>/dev/null | wc -l || true)
echo "casos: $(wc -l < "$here/cases.tsv") salida: $out vacuos_sin_launcher: $vacios"
