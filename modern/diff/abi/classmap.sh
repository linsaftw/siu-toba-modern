#!/usr/bin/env bash
# Genera el mapa de clases de un arbol para la sonda ABI: TSV "clase<TAB>ruta_relativa" (primera
# declaracion gana, orden estable). Uso: classmap.sh <raiz_del_arbol>   (salida a stdout)
set -euo pipefail
root="${1:?raiz del arbol}"
cd "$root"
rg --no-line-number --with-filename --no-heading -o -r '$1' -g '*.php' -g '!proyectos/**' \
  '^\s*(?:abstract\s+|final\s+)*(?:class|interface|trait|enum)\s+([A-Za-z_]\w*)' php \
  | awk -F: '{ n=$NF; f=substr($0, 1, length($0)-length(n)-1); if (!(tolower(n) in seen)) { seen[tolower(n)]=1; print n "\t" f } }' \
  | sort
