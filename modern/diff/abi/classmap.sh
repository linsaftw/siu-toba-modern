#!/usr/bin/env bash
# Genera el mapa de clases de un arbol para la sonda ABI: TSV "clase<TAB>ruta_relativa" (primera
# declaracion gana, orden estable). Uso: classmap.sh <raiz_del_arbol> [dir_a_escanear=php]  (salida a stdout)
# Para vendor/: classmap.sh <vendor> . | awk -F"\t" -v OFS="\t" '{ $2="vendor/" $2; print }'   (rutas relativas a la raiz del arbol)
set -euo pipefail
root="${1:?raiz del arbol}"
scan="${2:-php}"
cd "$root"
rg --no-line-number --with-filename --no-heading -o -r '$1' -g '*.php' -g '!proyectos/**' \
  '^\s*(?:abstract\s+|final\s+)*(?:class|interface|trait|enum)\s+([A-Za-z_]\w*)' "$scan" \
  | awk -F: '{ n=$NF; f=substr($0, 1, length($0)-length(n)-1); sub(/^\.\//, "", f); if (!(tolower(n) in seen)) { seen[tolower(n)]=1; print n "\t" f } }' \
  | sort
