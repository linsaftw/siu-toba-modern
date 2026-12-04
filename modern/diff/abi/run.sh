#!/usr/bin/env bash
# Diferencial de ABI PHP: para cada caso de cases.tsv (un archivo del nucleo) carga el archivo en
# baseline (tag v3.5.2) y candidato (HEAD) con abi_probe.php y compara las firmas publicas normalizadas.
# Uso: run.sh            (REPO y CANDIDATE_REF opcionales)
# Salida: <REPO>/.artifacts/abi/<run>/RESULTADOS.tsv (id, estado, exit base, exit cand, identico|DISTINTO)
# Pesado: flock sobre <REPO>/.artifacts/heavy.lock. Contenedor sin red, raiz en solo lectura.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="${REPO:-/run/media/linsaftw/SDD/GitHub/LinsaFTW/siu-toba-wt-integration}"
TAG="${BASELINE_TAG:-v3.5.2}"
CAND_REF="${CANDIDATE_REF:-HEAD}"
IMG="${DIFF_PHP_IMAGE:-siu-toba-php83:local}"
RUN="$(date +%Y%m%d%H%M%S)-$$"
OUT="$REPO/.artifacts/abi/$RUN"
mkdir -p "$REPO/.artifacts" "$OUT"
exec 9>"$REPO/.artifacts/heavy.lock"
flock 9
git -C "$REPO" archive "$TAG" | { mkdir -p "$OUT/src-base" && tar -x -C "$OUT/src-base"; }
git -C "$REPO" archive "$CAND_REF" | { mkdir -p "$OUT/src-cand" && tar -x -C "$OUT/src-cand"; }
# vendor/ no esta en git (gitignored): se monta solo lectura desde el arbol instalado con composer.lock
# (mismo lock en ambos lados; el punto de montaje existe vacio en la copia para que docker monte encima).
VENDOR_DIR="${VENDOR_DIR:-$REPO/vendor}"
for side in base cand; do mkdir -p "$OUT/src-$side/vendor"; done
echo "baseline=$(git -C "$REPO" rev-parse --short "$TAG^{commit}") candidato=$(git -C "$REPO" rev-parse --short "$CAND_REF") vendor=$VENDOR_DIR" | tee "$OUT/RESULTADOS.tsv"
printf 'id\testado\texit_base\texit_cand\tresultado\n' >> "$OUT/RESULTADOS.tsv"
uid="$(id -u):$(id -g)"
# Mapa de clases por lado (autocarga de dependencias de la sonda): arbol propio + vendor/ (rutas vendor/...).
for side in base cand; do
	{
		"$here/classmap.sh" "$OUT/src-$side"
		"$here/classmap.sh" "$VENDOR_DIR" . | awk -F'\t' -v OFS='\t' '{ $2="vendor/" $2; print }'
	} >"$OUT/map-$side.tsv"
done
CASES="${CASES:-$here/cases_full.tsv}"
echo "casos=$(grep -c . "$CASES") archivo=$CASES" | tee -a "$OUT/RESULTADOS.tsv"
while IFS=$'\t' read -r id rel pre; do
	[ -n "$id" ] || continue
	declare -A ex=()
	for side in base cand; do
		set +e
		docker run --rm --network none --read-only --tmpfs /tmp --user "$uid" -e HOME=/tmp \
			-e ABI_CLASSMAP=/map/classmap.tsv -v "$OUT/map-$side.tsv:/map/classmap.tsv:ro" \
			-v "$OUT/src-$side:/src:ro" -v "$VENDOR_DIR:/src/vendor:ro" -v "$here:/probe:ro" -w /probe "$IMG" \
			php -d include_path=.:/src/php abi_probe.php /src "$rel" $pre >"$OUT/$side.$id.raw" 2>"$OUT/$side.$id.stderr" </dev/null
		ex[$side]=$?
		set -e
		if [ "${ex[$side]}" -eq 0 ] && jq -S . "$OUT/$side.$id.raw" >"$OUT/$side.$id.json" 2>/dev/null; then :; else
			rm -f "$OUT/$side.$id.json"
		fi
	done
	estado="$(jq -r '.estado // "SIN_SALIDA"' "$OUT/base.$id.json" 2>/dev/null || echo SIN_SALIDA)"
	if [ -f "$OUT/base.$id.json" ] && [ -f "$OUT/cand.$id.json" ] && cmp -s "$OUT/base.$id.json" "$OUT/cand.$id.json"; then
		res=identico
	elif [ ! -f "$OUT/base.$id.json" ] && [ ! -f "$OUT/cand.$id.json" ] && cmp -s "$OUT/base.$id.raw" "$OUT/cand.$id.raw"; then
		res=ambos_fallan_igual
	else
		res=DISTINTO
	fi
	printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$estado" "${ex[base]}" "${ex[cand]}" "$res" | tee -a "$OUT/RESULTADOS.tsv"
	unset ex
done < "$CASES"
rm -rf "$OUT/src-base" "$OUT/src-cand"
echo "salida: $OUT"
