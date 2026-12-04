# Diferencial SIU-Toba (baseline vs fork)

Harness que levanta dos stacks identicos en Docker y compara sus salidas.

- Mismo runner PHP (`php@sha256:a59cecda...`, imagen `siu-toba-diff-runner:1` construida desde `modern/docker/toba-3.5.2`), mismo PostgreSQL (`postgres@sha256:64c8b0d3...`), mismos fixtures (`toba_testing` y `toba_referencia` cargados en `desarrollo`), mismo orden de ejecucion.
- Solo cambia el arbol: cada lado es `git archive <ref>` en una copia de trabajo bajo `/run/media/linsaftw/SDD/work/siu-diff-runs/<lado>/`. No se usan worktrees ni el arbol sucio.
- Los lados corren en serie. Cada lado tiene su propio PostgreSQL (`siu-diff-<lado>-pg`, puerto 7533) y su servidor (`siu-diff-<lado>-web`, puerto 8099). Al terminar, el lado elimina solo sus dos contenedores. No se tocan `docker-pg-1`, `siu-demo-*` ni otros.

## Capas comparadas

| Capa | Archivos | Fuente |
|---|---|---|
| HTTP | `http/<id>.headers`, `http/<id>.body`, `http/<id>.curlrc` | `battery/http.tsv`: 13 entradas `www/` (11 `aplicacion/servicios/rest` de proyectos y template, mas 2 `posteddata.php` de ckeditor), cada una con GET, GET con parametros invalidos y POST con formulario, mas `/` y un 404. Cookies en un frasco compartido. |
| CLI | `cli/<id>.stdout`, `.stderr`, `.exit` | `battery/cli.tsv`: los 11 grupos de comandos `toba` (`doc`, `instalacion`, `instalacion_silenciosa`, `instancia`, `item`, `nucleo`, `personalizacion`, `proyecto`, `servicios_web`, `test`, `toba`) con `--help`. |
| Unit | `unit/<categoria>.log`, `.exit` | `battery/unit.txt`: `toba test automaticos` por categoria y `todas`. Requiere el parche de `modern/COMPAT-HARNESS.md`. |
| BD | `db/pre|post/schema.sql`, `tablas.txt`, `filas.txt` | `pg_dump --schema-only` y filas de `apex_*` (`row_to_json`, ordenadas por texto), antes y despues de la bateria. |

Normalizacion: solo la de `NORMALIZATION.md`, aplicada por `normalize.sh`.

## Uso

```
modern/diff/run.sh                         # base, base2 (mismo ref), seg (modernization/seguridad), cli (modernization/cli)
PAIRS="base:base2" modern/diff/run.sh ...  # solo comparaciones elegidas
modern/diff/side.sh <etiqueta> <ref> <salida>   # un lado
modern/diff/compare.sh <salidaA> <A> <salidaB> <B> <dir-reporte>
```

Resultados: `modern/diff/out/<stamp>/sides/<lado>/` (crudo y `norm/`), `modern/diff/out/<stamp>/pairs/<A>-vs-<B>/report.{json,md}`, y el combinado `modern/diff/report.json` y `modern/diff/report.md`.

Criterio de exito: `base` vs `base2` (determinismo) debe dar cero artefactos distintos. Las comparaciones con el fork muestran diferencias reales; cada una debe ser un defecto o una decision explicita.

## Notas de montaje

- El servidor web usa `php -d auto_prepend_file=/work/setenv-prepend.php -S`. Ese prepend copia `TOBA_DIR`, `TOBA_INSTANCIA` y `TOBA_INSTALACION_DIR` a `$_SERVER`, equivalente a la directiva `SetEnv` de Apache. Sin el prepend, `php -S` no expone el entorno en `$_SERVER` y las entradas responden "Es necesario definir la variable 'TOBA_DIR'".
- Los contenedores corren como root. `side.sh` limpia la copia de trabajo con un contenedor efimero `alpine` antes de reutilizarla.

## Topes (evidencia bruta acotada)

- HTTP: cuerpo cortado a `DIFF_HTTP_CAP` (1 MiB) por `head -c`; `--max-time` `DIFF_HTTP_TIMEOUT` (20 s). Si se alcanza el tope queda anotado en `raw/http/<id>.curlerr`. Las cabeceras (`-D`) no tienen tope de bytes, solo de tiempo.
- CLI: stdout y stderr a `DIFF_CLI_CAP` (1 MiB), `timeout` `DIFF_CLI_TIMEOUT` (20 s) por caso, contenedor con nombre propio.
- Unit: salida a `DIFF_UNIT_CAP` (4 MiB) y `timeout` `DIFF_UNIT_TIMEOUT` (900 s) por categoria. Exit 124 = tiempo agotado (se anota en SUMMARY.txt).
- Limpieza: al salir se eliminan solo contenedores `siu-diff-<lado>-*`.

## Puertos

Puerto PostgreSQL y web: se toma el primero libre desde `DIFF_PG_PORT` (7533) y `PG+1`, comprobado con una conexion a `127.0.0.1:<puerto>` (no se usa cksum % N). Un puerto ocupado por otro servicio se salta. La eleccion queda registrada en la linea `puertos:` de SUMMARY.txt.

## Clasificacion de casos

| Grupo | Fichero | Origen | Que demuestra |
|---|---|---|---|
| Upstream | `battery/unit.txt` (categorias de `toba test automaticos`) | suite del propio framework | comportamiento que el upstream declara como test |
| Upstream | `battery/cli.tsv` (grupos `toba` con `--help`) | ayuda de la CLI | forma de la CLI, no logica de negocio |
| Probe propio | `battery/http.tsv` ids `e01`–`e26`, `raiz.*` | escritos en este harness | respuesta HTTP ante entradas validas e invalidas; credenciales ficticias |
| Probe propio | `battery/cli.tsv` c12–c16 y `battery/cli_c12_c16.tsv` | escritos en este harness | subcomandos de ayuda y comando inexistente |
| BD | `db/pre`, `db/post` | `pg_dump --schema-only` y filas `apex_*` | efectos de la bateria sobre el esquema |

Un caso "igual" entre 3.5.2 y 3.5.2 (determinismo) no prueba paridad. Una diferencia entre 3.4.3 y 3.5.2 es cambio de version, no defecto del candidato.

## Ejecucion (lock pesado)

```
flock -w 1800 <repo>/.artifacts/heavy.lock modern/diff/run.sh
```

Sin el lock no se ejecuta: el harness levanta PostgreSQL y servidores Docker y la maquina compartida no admite dos corridas a la vez. Esta version del harness fue validada solo con `bash -n` y `shellcheck`; la corrida real pendiente se documenta en PARITY.md.

## Limitaciones conocidas

- Una sola ejecucion por lado. La estabilidad se verifica con `base` vs `base2`, no con repeticiones.
- La bateria HTTP usa credenciales ficticias; no prueba un flujo de login completo autenticado.
- Los logs de `toba` (`logs_comandos`, `comandos.log`) quedan en la copia de trabajo y no se comparan.
