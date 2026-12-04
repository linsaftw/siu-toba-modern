#!/usr/bin/env bash
# Clasifica una corrida de run.sh: por caso, cuenta simbolos de baseline y candidato y separa las firmas
# quitadas o cambiadas (solo en baseline) de las agregadas (solo en candidato).
# Uso: diff_firmas.sh <dir_corrida>   -> TSV en stdout
# Clasificacion: identico | aditivo (solo agregadas) | quitado_o_cambiado (revisar: regresion o divergencia documentada)
set -euo pipefail
dir="${1:?dir de corrida}"
lineas() {
  jq -r '
    (.clases // [])[] as $c
    | ( "C|\($c.nombre)|\($c.tipo)|\($c.abstract)|\($c.final)|\($c.padre)|\($c.interfaces|join(","))",
        ($c.constantes[]? | "K|\($c.nombre)|\(.nombre)|\(.valor|tojson)"),
        ($c.propiedades[]? | "P|\($c.nombre)|\(.nombre)|\(.visibilidad)|\(.static)|\(.tipo)|\(.default|tojson)"),
        ($c.metodos[]? | "M|\($c.nombre)|\(.nombre)|\(.visibilidad)|\(.static)|\(.abstract)|\(.final)|\(.retorno)|\(.parametros|tojson)") ),
    ((.funciones // [])[] | "F|\(.nombre)|\(.retorno)|\(.parametros|tojson)")' "$1" | LC_ALL=C sort
}
printf 'id\tC_base\tM_base\tP_base\tK_base\tF_base\tC_ok\tM_ok\tP_ok\tK_ok\tF_ok\tquitadas_o_cambiadas\tagregadas\tclasificacion\n'
while IFS=$'\t' read -r id estado eb ec res; do
  [ "$id" = "id" ] && continue
  b="$dir/base.$id.json"; c="$dir/cand.$id.json"
  if [ ! -f "$b" ] || [ ! -f "$c" ]; then
    printf '%s\t-\t-\t-\t-\t-\t-\t-\t-\t-\t-\t-\t-\tSIN_SALIDA(%s)\n' "$id" "$estado"; continue
  fi
  lb="$(mktemp -p "$dir" .lb.XXXX)"; lc="$(mktemp -p "$dir" .lc.XXXX)"
  lineas "$b" >"$lb"; lineas "$c" >"$lc"
  quit="$(LC_ALL=C comm -23 "$lb" "$lc" | wc -l)"
  agr="$(LC_ALL=C comm -13 "$lb" "$lc" | wc -l)"
  ok="$(LC_ALL=C comm -12 "$lb" "$lc")"
  cnt() { printf '%s\n' "$1" | grep -c "^$2|" || true; }
  okc() { printf '%s\n' "$ok" | grep -c "^$1|" || true; }
  if [ "$quit" -eq 0 ] && [ "$agr" -eq 0 ]; then cl=identico
  elif [ "$quit" -eq 0 ]; then cl=aditivo
  else cl=quitado_o_cambiado; fi
  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$id" \
    "$(cnt "$(cat "$lb")" C)" "$(cnt "$(cat "$lb")" M)" "$(cnt "$(cat "$lb")" P)" "$(cnt "$(cat "$lb")" K)" "$(cnt "$(cat "$lb")" F)" \
    "$(okc C)" "$(okc M)" "$(okc P)" "$(okc K)" "$(okc F)" "$quit" "$agr" "$cl"
  rm -f "$lb" "$lc"
done < <(tail -n +4 "$dir/RESULTADOS.tsv")
