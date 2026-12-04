#!/usr/bin/env bash
# Genera casos ABI para vendor/ (Composer, no esta en git: se lee del arbol instalado desde composer.lock).
# Uso: gen_cases_vendor.sh <vendor_dir>   (stdout: id<TAB>vendor/ruta.php, un caso por archivo que declara tipo)
set -euo pipefail
vdir="${1:?vendor dir}"
cd "$(dirname "$vdir")"
rg -l -g '*.php' -E utf8 '^\s*((abstract|final)\s+)*(class|interface|trait|enum)\s+[A-Za-z_]' "$(basename "$vdir")" \
  | LC_ALL=C sort -u | while IFS= read -r rel; do
  id="abi_vendor_$(printf '%s' "${rel#vendor/}" | sed -E 's/\.php$//; s/[^A-Za-z0-9]+/_/g')"
  printf '%s\t%s\n' "$id" "$rel"
done
