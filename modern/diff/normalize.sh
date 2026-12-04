#!/usr/bin/env bash
# Normalizacion unica del diferencial. Solo no determinismo documentado en NORMALIZATION.md.
# Uso: normalize.sh <entrada> <salida> <puerto-web>
set -eu
in="$1"; out="$2"; port="${3:?puerto web}"
mkdir -p "$(dirname "$out")"
sed -E \
  -e "s#(localhost|127\.0\.0\.1):${port}#<HOST>#g" \
  -e 's#^Date: .*#Date: <DATE>#' \
  -e 's#^Last-Modified: .*#Last-Modified: <LM>#I' \
  -e 's#^Content-Length: [0-9]+#Content-Length: <LEN>#I' \
  -e 's#^(Set-Cookie: [^=;]+)=[^;]*#\1=<COOKIE>#I' \
  -e 's#PHPSESSID=[A-Za-z0-9,-]+#PHPSESSID=<SID>#g' \
  -e 's#[0-9]{4}-[0-9]{2}-[0-9]{2}[ T][0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?#<TS>#g' \
  -e 's#TIEMPO: [0-9,.]+ segundos#TIEMPO: <N> segundos#g' \
  -e 's#\bst[0-9a-f]{10,}\.[0-9]+#<AH>#g' \
  -e 's#[0-9a-f]{1,64}\.[A-Za-z0-9_-]{20,}\.[A-Za-z0-9_-]{20,}#<CSTOKEN>#g' \
  -e 's#^\\(un)?restrict [A-Za-z0-9]+#\\\1restrict <KEY>#' \
  -e 's#\b[a-f0-9]{32,64}\b#<HEX>#g' \
  "$in" > "$out"
