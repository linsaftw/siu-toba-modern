#!/usr/bin/env bash
# Diferencial SIU-Toba: ejecuta los lados (side.sh) y las comparaciones (compare.sh).
# Uso: run.sh [etiqueta=ref ...]
#      Por defecto: base=v3.5.2 base2=v3.5.2 (determinismo 3.5.2), b343=v3.4.3 b343b=v3.4.3 (determinismo 3.4.3),
#      seg=modernization/seguridad cli=modernization/cli (candidatos contra 3.5.2).
#      Comparaciones por defecto: base:base2 b343:b343b base:seg base:cli.
#      Variables: PAIRS="a:b c:d" para cambiarlas. Comparar 3.4.3 contra 3.5.2 (base:b343) mide cambio de version,
#      no defecto del candidato: solo como opcion explicita.
#      Lock pesado obligatorio: flock -w 1800 <repo>/.artifacts/heavy.lock modern/diff/run.sh
#      SKIP_SIDES=<stamp> reutiliza lados ya ejecutados en out/<stamp>/sides/.
# Salida: modern/diff/out/<stamp>/{sides,pairs}/ y modern/diff/report.json + report.md (combinado).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STAMP="${SKIP_SIDES:-$(date +%Y%m%dT%H%M%S)}"
ROOT="$HERE/out/$STAMP"
mkdir -p "$ROOT/sides" "$ROOT/pairs"

if [ "$#" -gt 0 ]; then SIDES=("$@"); else SIDES=("base=v3.5.2" "base2=v3.5.2" "b343=v3.4.3" "b343b=v3.4.3" "seg=modernization/seguridad" "cli=modernization/cli"); fi
PAIRS="${PAIRS:-base:base2 b343:b343b base:seg base:cli}"
REPO="$(cd "$HERE/../.." && pwd)"

if [ -z "${SKIP_SIDES:-}" ]; then
  for s in "${SIDES[@]}"; do
    label="${s%%=*}"; ref="${s#*=}"
    echo "### lado $label ($ref)"
    "$HERE/side.sh" "$label" "$ref" "$ROOT/sides/$label" || echo "lado $label fallo (ver $ROOT/sides/$label/SUMMARY.txt)"
  done
fi

for p in $PAIRS; do
  L="${p%%:*}"; R="${p#*:}"
  echo "### comparacion $L vs $R"
  "$HERE/compare.sh" "$ROOT/sides/$L" "$L" "$ROOT/sides/$R" "$R" "$ROOT/pairs/$L-vs-$R"
done

# Reporte combinado en modern/diff/report.{json,md}
COMB="$ROOT/pairs"
jq -s '{stamp: "'"$STAMP"'", comparaciones: .}' "$COMB"/*/report.json > "$HERE/report.json"
{
  echo "# Diferencial SIU-Toba (stamp $STAMP)"
  echo
  for d in "$COMB"/*/; do
    cat "$d/report.md"
    echo
    echo "---"
    echo
  done
} > "$HERE/report.md"
echo "reporte: $HERE/report.json y $HERE/report.md (stamp $STAMP; repo $REPO)"
