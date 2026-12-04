#!/usr/bin/env bash
# Genera cases.tsv (id<TAB>ruta) con todos los archivos del alcance que declaran clase, interfaz, trait o enum
# en baseline (TAG) o candidato (REF), leidos de git (sin checkout). Alcance por defecto: php/nucleo (incluye
# php/nucleo/lib/rest), php/lib, php/modelo. Otro alcance: SCOPE="php/3ros" gen_cases.sh <repo> <tag> <ref>.
# Uso: gen_cases.sh <repo> <tag> <ref>  (stdout)
set -euo pipefail
repo="${1:?repo}"; tag="${2:?tag}"; ref="${3:?ref}"
scope="${SCOPE:-php/nucleo php/lib php/modelo}"
{
  git -C "$repo" grep -l -E '^[[:space:]]*((abstract|final)[[:space:]]+)*(class|interface|trait|enum)[[:space:]]+[A-Za-z_]' "$tag" -- $scope || true
  git -C "$repo" grep -l -E '^[[:space:]]*((abstract|final)[[:space:]]+)*(class|interface|trait|enum)[[:space:]]+[A-Za-z_]' "$ref" -- $scope || true
} | sed -E 's#^[^:]+:##' | LC_ALL=C sort -u | while IFS= read -r rel; do
  id="abi_$(printf '%s' "${rel#php/}" | sed -E 's/\.php$//; s/[^A-Za-z0-9]+/_/g')"
  printf '%s\t%s\n' "$id" "$rel"
done
