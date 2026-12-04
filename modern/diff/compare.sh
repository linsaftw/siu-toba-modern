#!/usr/bin/env bash
# Compara dos salidas normalizadas (norm/) producidas por side.sh y escribe report.json y report.md.
# Uso: compare.sh <salida-izq> <etiqueta-izq> <salida-der> <etiqueta-der> <dir-reporte>
set -uo pipefail
L="$1"; LL="$2"; R="$3"; RL="$4"; REP="$5"
mkdir -p "$REP"
CHECKS="$REP/checks.ndjson"
: > "$CHECKS"

{ (cd "$L/norm" && find . -type f); (cd "$R/norm" && find . -type f); } | sed 's#^\./##' | sort -u > "$REP/files.txt"

while read -r rel; do
  [ -z "$rel" ] && continue
  a="$L/norm/$rel"; b="$R/norm/$rel"
  layer="${rel%%/*}"
  ndiff=0; excerpt=""
  if [ ! -f "$a" ]; then st=only_right
  elif [ ! -f "$b" ]; then st=only_left
  elif cmp -s "$a" "$b"; then st=same
  else
    st=different
    ndiff=$(diff "$a" "$b" | grep -c '^[<>]')
    excerpt=$(diff -u "$a" "$b" | head -n 60)
  fi
  jq -cn --arg layer "$layer" --arg id "$rel" --arg st "$st" --argjson n "$ndiff" --arg ex "$excerpt" \
    '{layer:$layer,id:$id,status:$st,changed_lines:$n,excerpt:$ex}' >> "$CHECKS"
done < "$REP/files.txt"

# Estado HTTP por peticion (primera linea de cabecera) y codigo de salida CLI/unit por lado.
: > "$REP/http_status.ndjson"; : > "$REP/cli_exit.ndjson"; : > "$REP/unit_status.ndjson"
for h in "$L"/norm/http/*.headers; do
  id="$(basename "$h" .headers)"
  ls_="$(head -n1 "$h" | tr -d '\r')"
  rs_="$(head -n1 "$R/norm/http/$id.headers" 2>/dev/null | tr -d '\r')"
  jq -cn --arg id "$id" --arg l "$ls_" --arg r "$rs_" '{id:$id,left:$l,right:$r,same:($l==$r)}' >> "$REP/http_status.ndjson"
done

for e in "$L"/norm/cli/*.exit; do
  id="$(basename "$e" .exit)"
  jq -cn --arg id "$id" --arg l "$(cat "$e")" --arg r "$(cat "$R/norm/cli/$id.exit" 2>/dev/null)" \
    '{id:$id,left_exit:$l,right_exit:$r,same:($l==$r)}' >> "$REP/cli_exit.ndjson"
done
for e in "$L"/norm/unit/*.exit; do
  cat_="$(basename "$e" .exit)"
  lc="$(grep -E '^(OK|FAILURES|Fatal error)|Test cases run|Passes:' "$L/norm/unit/$cat_.log" 2>/dev/null | tail -n 3 | tr '\n' ' ')"
  rc="$(grep -E '^(OK|FAILURES|Fatal error)|Test cases run|Passes:' "$R/norm/unit/$cat_.log" 2>/dev/null | tail -n 3 | tr '\n' ' ')"
  jq -cn --arg id "$cat_" --arg l "$(cat "$e")" --arg r "$(cat "$R/norm/unit/$cat_.exit" 2>/dev/null)" \
    --arg lc "$lc" --arg rc "$rc" \
    '{id:$id,left_exit:$l,right_exit:$r,left_summary:$lc,right_summary:$rc,same:(($l==$r) and ($lc==$rc))}' >> "$REP/unit_status.ndjson"
done

jq -s --arg L "$LL" --arg R "$RL" \
  --slurpfile http "$REP/http_status.ndjson" \
  --slurpfile cli "$REP/cli_exit.ndjson" \
  --slurpfile unit "$REP/unit_status.ndjson" '
  {
    left: $L, right: $R,
    normalizacion: "modern/diff/NORMALIZATION.md",
    totales: {
      artefactos: length,
      iguales: (map(select(.status=="same"))|length),
      distintos: (map(select(.status=="different"))|length),
      solo_izquierda: (map(select(.status=="only_left"))|length),
      solo_derecha: (map(select(.status=="only_right"))|length),
      peticiones_http: ($http|length),
      peticiones_http_con_estado_distinto: ($http|map(select(.same|not))|length),
      comandos_cli: ($cli|length),
      comandos_cli_distintos: ($cli|map(select(.same|not))|length),
      categorias_unit: ($unit|length),
      categorias_unit_distintas: ($unit|map(select(.same|not))|length)
    },
    por_capa: (group_by(.layer)|map({layer:.[0].layer, artefactos:length,
        iguales:(map(select(.status=="same"))|length),
        distintos:(map(select(.status!="same"))|length)})),
    http: $http, cli: $cli, unit: $unit,
    artefactos: .
  }' "$CHECKS" > "$REP/report.json"

{
  echo "# Diferencial: $LL vs $RL"
  echo
  jq -r '"Artefactos comparados: \(.totales.artefactos). Iguales: \(.totales.iguales). Distintos: \(.totales.distintos). Solo en un lado: \(.totales.solo_izquierda + .totales.solo_derecha)."' "$REP/report.json"
  echo
  echo "## Por capa"
  echo
  echo "| capa | artefactos | iguales | distintos |"
  echo "|---|---|---|---|"
  jq -r '.por_capa[] | "| \(.layer) | \(.artefactos) | \(.iguales) | \(.distintos) |"' "$REP/report.json"
  echo
  echo "## HTTP (estado de la primera linea)"
  echo
  echo "| peticion | $LL | $RL | igual |"
  echo "|---|---|---|---|"
  jq -r '.http[] | "| \(.id) | \(.left) | \(.right) | \(if .same then "si" else "NO" end) |"' "$REP/report.json"
  echo
  echo "## CLI (codigo de salida)"
  echo
  echo "| comando | $LL | $RL | igual |"
  echo "|---|---|---|---|"
  jq -r '.cli[] | "| \(.id) | \(.left_exit) | \(.right_exit) | \(if .same then "si" else "NO" end) |"' "$REP/report.json"
  echo
  echo "## Unit (codigo de salida y resumen)"
  echo
  jq -r '.unit[] | "- \(.id): exit \(.left_exit) vs \(.right_exit); \(if .same then "igual" else "DISTINTO" end). Resumen izq: `\(.left_summary)` der: `\(.right_summary)`"' "$REP/report.json"
  echo
  echo "## Artefactos distintos (primeras 60 lineas de diff por archivo)"
  echo
  jq -r '.artefactos[] | select(.status!="same") | "### \(.layer)/\(.id) [\(.status)] lineas cambiadas: \(.changed_lines)\n\n```diff\n\(.excerpt)\n```\n"' "$REP/report.json"
} > "$REP/report.md"
echo "report: $REP/report.json $REP/report.md"
