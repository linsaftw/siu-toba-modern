# Paridad verificada: SIU-Toba baseline vs candidato

Fecha: 2026-12-03. Baseline: `6219e6127` (v3.5.2 + compat) y v3.4.3 (`e7efa797e`, con parche de compat sin commit). Candidato: `modernization/integration` = `2b2113442` (HEAD del worktree `SIU/modern/.worktrees/integration`, 2026-12-04; el valor anterior `191fb6547` queda obsoleto).

## 0. Resumen vigente (2026-12-04, iteracion 4: recalculo)

Candidato de esta entrega: `modernization/integration` HEAD `a2ca592b7`. Baseline: `v3.5.2` = `acb20a865`. Esta seccion reemplaza las cifras de 3.4 y 3.6 (ver 3.7).

- Paridad ABI = **igualdad de firmas publicas** (clases, metodos, propiedades, constantes, funciones, tipos, defaults). **No es paridad de comportamiento**: no mide cuerpos de metodos, efectos en BD ni salidas HTTP.
- Firmas verificadas en archivos con cambio real de bytes entre v3.5.2 y el candidato: **16 clases y 382 metodos** (18 archivos evaluados). Firmas quitadas o cambiadas: **0**. Firmas agregadas: 29 (aditivo).
- Porcentaje sobre el framework propio (`php/` sin `php/3ros`: 605 clases y 6554 metodos = 7159): **398 / 7159 = 5.56%**.
- Porcentaje sobre el total de `symbols.json` (43046, incluye vendor y 3ros): **422 / 43046 = 0.98%** (422 = 398 + 24 de CLI 11 y endpoints 13 de 3.3).
- `php/3ros` (242 clases, 2137 metodos): 0 verificados. Cero archivos cambiados entre tag y candidato; no es objetivo de paridad de producto.
- `vendor/` (3069 clases, 20502 metodos): 0 verificados. Mismo arbol en ambos lados; no es objetivo de paridad de producto.
- CLI, 5 casos nuevos c12 a c16 (seccion 3.7.2): **5/5 iguales** (exit, stderr y stdout salvo la linea de tiempo). Esta cifra es de una corrida anterior; no se reprodujo en la corrida 20261204-node (ver abajo).
- CLI, corrida `20261204-node` (`siu-toba-node/scripts/parity-cli.sh`, bateria `cli.tsv` + `cli_c12_c16.tsv`, baseline `siu-toba-baseline:3.5.2`): **exit igual 0/65, stdout igual 0/65**. El CLI Node (`siu-toba-node`) responde exit 2 con su uso (`versions|catalog|install-args|install-gate|parity`) a los 65 casos; el PHP responde exit 0. El CLI Node no ejecuta los comandos de Toba; la paridad CLI no esta lograda. Artefactos: `siu-toba-node/.artifacts/parity-cli-20261204-node/summary.tsv`.

## 1. Suite upstream (`modern/scripts/baseline.sh`, categorias y `todas`)

Fuente: lineas `Test cases run: X/Y, Passes, Failures, Exceptions` de `.artifacts/<tag>/07-<cat>.log`.

| Categoria | v3.4.3 (pasados / fallados / excepciones) | Candidato (pasados / fallados / excepciones) | Veredicto |
|---|---|---|---|
| varios | 51 / 3 / 8 | 51 / 3 / 8 | igual |
| objetos | 28 / 0 / 159 | 28 / 0 / 64 | mejor (menos excepciones) |
| items | 6 / 0 / 8 | 6 / 0 / 8 | igual |
| administrador | 15 / 0 / 25 | 15 / 0 / 25 | igual |
| ef | 0 / 0 / 19 | 0 / 0 / 19 | igual |
| todas (22 casos) | 97 / 4 / 218 | 97 / 4 / 123 | sin empeorar |

Lectura: pasados y fallados son identicos en todas las categorias. Excepciones bajan de 218 a 123. La diferencia en `objetos` (159 frente a 64) no esta explicada; el candidato coincide con el baseline 3.5.2 (64), asi que no es deriva del candidato. Es la diferencia entre ramas del baseline, no una mejora de producto demostrada.

Caveat: `todas` no es gate. `toba test automaticos` sale con 0 aunque haya fallos. Las 4 fallas y 123 excepciones son preexistentes (ver `modern/VERIFY-REAL-REGRESSIONS.md`).

Lint: 9 archivos con error de sintaxis en `php/3ros/` en ambos lados (mismo conteo).

## 2. Diferencial de superficie (`modern/diff/run.sh`, corrida 20261203T230002)

208 artefactos (CLI 33, DB 8, HTTP 155, unit 12): 208 iguales, 0 distintos.

**Estado honesto (2026-12-04, slot 32).** La cifra 208/208 es de la corrida `20261203T230002`, con etiquetas `base` vs `integ` en su reporte, y no se reejecuto. Lo que se cambio en `modern/diff/` despues de esa corrida:

- `side.sh`: puertos PG y web elegidos en vivo como primeros libres (antes fijos 7533/8099); topes de bytes y tiempo por caso para HTTP (1 MiB, 20 s), CLI (1 MiB, 20 s) y unit (4 MiB, 900 s); limpieza solo de contenedores `siu-diff-<lado>-*`.
- `run.sh`: lados por version: `base`/`base2` (v3.5.2) y `b343`/`b343b` (v3.4.3), con su determinismo propio. La comparacion `base:b343` queda fuera por defecto porque mide cambio de version.
- `README.md`: clasificacion upstream / probe propio / BD y tabla de topes.

Validacion hecha: `bash -n` y `shellcheck` sobre `run.sh`, `side.sh`, `compare.sh`, `normalize.sh`; prueba de la funcion de puerto libre (devolvio 7534 porque 7533 ya estaba en uso en esta maquina).

Lo NO verificado: la corrida nueva del harness (lados `b343`/`b343b` y los topes en vivo) no se ejecuto; por eso no hay cifra nueva para 3.4.3 en este reporte. La cifra 3.4.3 de 97 pass / 4 fail (seccion 1, tabla de categorias) viene de corridas previas de la suite, no de este harness. `docs/compatibility/matrix.yml` citado en el reporte anterior no existe en este repo. El diferencial mide solo la superficie de la bateria (CLI help, 155 HTTP con credenciales ficticias, 12 categorias unit, 8 tablas): no demuestra equivalencia de toda clase o extension.

Siguiente paso: ejecutar `flock -w 1800 <repo>/.artifacts/heavy.lock modern/diff/run.sh` y reemplazar esta seccion con el stamp, los conteos por capa y los distintos reales.

## 3. Porcentaje verificado sobre `modern/inventory/symbols.json`

Superficie declarada en `symbols.json` (campo `counts`):

| Simbolo | Cantidad |
|---|---|
| clases + interfaces + traits + enums + anonimas | 5630 + 231 + 84 + 8 + 15 = 5968 |
| funciones de archivo | 407 |
| constantes (const + define) | 101 + 699 = 800 |
| metodos (publicos + protegidos + privados) | 28975 + 3299 + 2978 = 35252 |
| endpoints web PHP | 13 |
| comandos CLI | 11 |
| tablas apex_* referenciadas | 577 |
| proyectos + entry points bin | 5 + 13 = 18 |

Total: 5968 + 407 + 800 + 35252 + 13 + 11 + 577 + 18 = **43046**.

Verificado por ejecucion identica en ambos lados (`diff` 208/208):
- Comandos CLI: 11 de 11 (solo `--help`, exit 0 en ambos).
- Endpoints web: 13 de 13 (estado, cabeceras y cuerpo normalizados iguales; sin POST con formularios reales).

Total verificado: 24 / 43046 = **0.056%**.

Clases, funciones, metodos y tablas apex: 0 verificados por paridad directa. La suite cubre parte del codigo pero tiene 123 excepciones en ambos lados, asi que no cuenta como paridad por simbolo.

Advertencia: el denominador incluye `vendor/` (3017 archivos PHP). Un porcentaje sobre el framework solo (`php/`, `proyectos/`, `www/`, `bin/`, `src/`) requiere un recorte por area que aun no se hizo.

### 3.1 Denominador separado por area (2026-12-04, desde `symbols.json.counts` y `coverage.php_by_area`)

Las cifras por area salen de `coverage.php_by_area` (clases+interfaces+traits+enums+anonimas, funciones y metodos; suman exactamente los totales de la tabla de arriba).

| Area | Clases y tipos | Funciones | Metodos | Total |
|---|---|---|---|---|
| framework (`php/`, `proyectos/`, `www/`, `bin/`, `src/`) | 2899 | 146 | 14750 | 17795 |
| vendor (`vendor/`, 3rd party) | 3069 | 250 | 20502 | 23821 |
| modern (`modern/`) | 0 | 11 | 0 | 11 |
| sin area (constantes 800, tablas apex 577, endpoints web 13, comandos CLI 11, proyectos+bin 18) | | | | 1419 |

Control: 17795 + 23821 + 11 + 1419 = 43046 (igual al total de la seccion 3).

Verificados (sin cambios en esta seccion; ver 3.2): endpoints web 13 y comandos CLI 11, ambos contados en la fila "sin area".
- Sobre el total 43046: 24 / 43046 = 0.056%.
- Sobre el denominador de framework mas sin area (sin vendor ni modern): 24 / 19214 = 0.12%.
- Sobre vendor: 0 verificados (0 / 23821); vendor no es objetivo de paridad y no se reporta como porcentaje de producto.
- Por simbolo en framework (clases, funciones, metodos): 0 verificados por paridad directa.

### 3.2 Diferencial CLI ampliado (2026-12-04)

- Corrida: `modern/diff/cli/run.sh` sobre el worktree `SIU/modern/.worktrees/integration` (rama `modernization/integration`, candidato con cambios sin commitear de esa sesion) contra `v3.5.2` (`git archive`). Imagen: `siu-toba-php83:local`. Bajo `.artifacts/heavy.lock`.
- Artefactos: `.artifacts/cli-20261204T021219/` del worktree de integracion.
- Casos: 47 (38 en `cases.tsv` antes de esta entrega, mas 9 nuevos). Resultado: 47 iguales, 0 distintos, exit 0 en ambos lados, 0 casos vacuos (sin "No se encuentra la carpeta de Toba").
- Divergencias intencionales: ninguna en la CLI. Las dos divergencias intencionales (404 en REST) estan en REST, no en la CLI, y no se ejecutaron en esta corrida (ver 3.3).
- Los casos cubren nombres validos de comando de primer nivel (`--help`) y entradas de nombre inexistente o inseguro. Los 11 simbolos CLI de `symbols.json` no se mapearon uno a uno: el conteo verificado de simbolos se mantiene en 11 (no se sube).

### 3.3 REST y prueba de contrato de errores (2026-12-04)

- Metodo (no interactivo, sin stdin): `modern/dropin/errores_contrato.sh` (en el worktree de integracion). Instalacion con `php bin/toba instalacion instalar ... --alias-nucleo toba --schema-toba desarrollo --no-interactive`. Sin `--alias-nucleo` el instalador pide "Nombre del Alias" por stdin y con stdin cerrado termina en EOF (`.artifacts/3.5.2/06-install.log`). Postgres 18 propio en `127.0.0.1:7741`, contenedor `toba-errc-pg-<run>`, removido al final. Imagen PHP: `siu-toba-baseline:3.5.2`. Bajo `.artifacts/heavy.lock`.
- Gate de instalacion: el exit code NO es confiable. En una corrida previa `instalar` y `proyecto cargar` salieron 0 con `ERROR ejecutando SQL` en el log (base ya creada por el instalador). El script exige: sin `ERROR` en el log y `apex_proyecto` presente en `desarrollo`.
- Fuentes: baseline `v3.5.2` = `acb20a865`; candidato `2b2113442` (integracion, HEAD del worktree). El `ErroresContratoTest.php` no existe en el tag: se copio byte a byte del candidato (sha256 `e24edf45...`) al arbol baseline. Solo ese archivo de test.
- Artefactos: `.artifacts/errcontrato/20261204023204-546787/` del worktree de integracion (`RESULTADOS.txt`, `out-base/`, `out-base-autent/`, `out-cand/`).

| Variante | Instalacion (gate) | ErroresContratoTest | Resultado |
|---|---|---|---|
| baseline `v3.5.2`, codigo y config tal cual instalada | OK | rc 255 | `Fatal error` en el primer pedido (`toba_ini::get('autenticacion')` sin default, `toba_rest.php:178`). 0 casos evaluados |
| baseline `v3.5.2` + solo config `autenticacion = basic` en `rest/servidor.ini` (sin cambio de codigo) | OK (misma base) | rc 1 | 7 pruebas, 2 fallas: persona inexistente responde 200 (esperado 404); ruta inexistente responde 500 (esperado 404). 5 ok |
| candidato `2b2113442` | OK | rc 0 | 7 pruebas, 0 fallas |

- Las dos fallas del baseline son las desviaciones 404 intencionales (`MODIFICACIONES.md`, seccion 2026-12-04): divergencia esperada, no paridad identica. Coinciden con lo declarado en el commit.
- Divergencia adicional, distinta de los 404: el baseline sin la clave `autenticacion` aborta con `Fatal error`; el candidato usa `basic` por defecto (`0c1cce28c`, documentado en `MODIFICACIONES.md`, seccion `toba_rest.php`, `get_metodos_autenticacion()`). Es un cambio de producto intencional, no regresion.
- `php -l` PASS sobre `php/nucleo/lib/toba_rest.php`, `recurso_deportes.php` y `ErroresContratoTest.php` (imagen `siu-toba-php83:local`, corrida anterior).

#### 3.3.1 Otros tests REST del arbol (2026-12-04)

- `ContratoSwaggerTest.php`: NOT_RUN. Ejecutado con `TEST_REL=... modern/dropin/errores_contrato.sh` (run `20261204032101-1000736`, instalacion OK en ambos lados). Sale con exit 2 en ambos: `uso: php ContratoSwaggerTest.php <guarani_v1.json> <guarani_v2.json>`. Requiere los dos Swagger de Guarani v1/v2, que no estan versionados en ningun repo del workspace. El test compara esos JSON, no el codigo Toba, asi que no es un diferencial baseline vs candidato: el resultado seria igual por construccion. Pendiente: aportar los JSON (fuera del repo) y correrlo solo como control de documentacion.
- `personas/recurso_personasTest.php`, `personas/deportes/recurso_deportesTest.php`, `personas/juegos_de_mesa/recurso_juegos_de_mesaTest.php`: EJECUTADO con PHPUnit 7.5.20 en imagen propia (run `20261204042047-1520874`, ver 3.5). 9 pruebas: 0 pasan en baseline y candidato; 5 errores y 4 omitidas por dependencia en ambos. Sin regresion nueva.
- Corpus nuevo de metadatos/sesion/CLI: NOT_RUN en esta entrega (no se agregaron casos).

### 3.4 Corpus ampliado ABI, sesiones (2026-12-04, iteracion 2)

Antes (corte 3.3): 24 simbolos verificados (11 CLI + 13 endpoints) sobre 43046; 24 / 19214 sin vendor = 0.12%.

- ABI PHP (`modern/diff/abi/run.sh`, sonda `abi_probe.php`): 8 casos, cada uno carga UN archivo del nucleo en baseline `v3.5.2` (`acb20a865`) y candidato `HEAD` (`50376ffc4`, `git archive`) en `siu-toba-php83:local`, `--network none`, raiz en solo lectura. Vuelca firmas publicas (clases, metodos, propiedades, constantes, funciones, tipos, defaults escalares), canonicas con `jq -S`. Artefactos: `.artifacts/abi/20261204034649-1231706/` (worktree de integracion). Bajo `.artifacts/heavy.lock`.
  - Identicos (7): `toba_nucleo`, `toba_manejador_archivos`, `toba_ini` (`php/lib/toba_ini.php`), `toba_rest`, `toba_session_files_handler`, `toba_session_memcached_handler`, `toba_firma_digital`.
  - DISTINTO (1): `toba_session_handler`. El candidato agrega el metodo protegido `get_security_settings()` y la propiedad protegida `hardened_settings`. Clasificacion: divergencia intencional, documentada en `MODIFICACIONES.md` (perfil `TOBA_SESSION_PROFILE=hardened`, commits `8ce3d7da1` y `585dcacca`). Son aditivos y no cambian firmas existentes. El caso por defecto sigue igual en sesiones (ver abajo).
  - Regresiones de ABI: 0.
  - Primera corrida: `session_handler_files` y `session_handler_memcached` daban `Class "toba_session_handler" not found` (falla de carga, no de ABI). Se corrigio con precargas (`pre` en `cases.tsv`), no con cambios de codigo.
- Sesiones: `php/testing/seguridad/run_docker.sh` (baseline `v3.5.2` vs fork, `php:8.3-cli`) bajo `flock .artifacts/heavy.lock`: 6 de 6 checks OK (CLI y HTTP por defecto identicos al baseline; perfil `hardened` con HttpOnly y SameSite=Lax, Secure solo en HTTPS; seteo individual SameSite=None sin HttpOnly). Artefactos: `.artifacts/seguridad-flock-*/out` del worktree de integracion.
- Simbolos verificados por firma identica en esta entrega: 7 clases y 101 metodos (propiedades 16 y constantes 1 se reportan aparte; no entran en el denominador de `symbols.json`). Clases: 7 de 5968 (filas "clases y tipos"; los 7 archivos estan en `php/` y `php/lib/`, area framework). Metodos: 101 de 35252 (fila "metodos").
- Nuevo total verificado: 24 + 7 + 101 = **132**.
  - Sobre 43046: 132 / 43046 = **0.307%** (antes 0.056%).
  - Sobre framework mas sin area (19214, sin vendor ni modern): 132 / 19214 = **0.687%** (antes 0.12%).
  - Vendor: 0 verificados (0 / 23821), igual que antes.
- Mapeo caso -> simbolos (clases / metodos): toba_nucleo 1/39; toba_manejador_archivos 1/20; toba_ini 1/13; toba_rest 1/18; toba_session_files_handler 1/1; toba_session_memcached_handler 1/0; toba_firma_digital 1/10. `toba_session_handler` (DISTINTO) no suma.
- Nota de denominador: el 0.687% sin vendor asume que los 132 simbolos estan dentro de framework mas sin area (19214); los 7 archivos son framework, asi que la cuenta es consistente. Pero el 19214 ya incluye las 1419 unidades "sin area" (constantes, tablas, endpoints, CLI), y los 24 simbolos previos (CLI y endpoints) estan ahi, por lo que la comparacion se mantiene.

NOT_RUN en esta entrega (con motivo):
- CLI con subcomandos nuevos: no se agregaron casos (la bateria de 47 casos de `modern/diff/cli/` sigue igual y no se identificaron subcomandos nuevos sin cubrir).
- Fingerprint SQL/esquema tras instalacion no interactiva baseline vs candidato (`modern/dropin/run.sh`): NOT_RUN. Costo de Postgres y suites por caso; pendiente con `CASES="sin_override"`.
- PHPUnit REST de `proyectos/toba_referencia` (`personas/*Test.php`): EJECUTADO, 0/9 pasan en baseline y candidato (ver 3.5). Bloqueo compartido: la suite corre sin solicitud HTTP y `toba_logger_ws` pide `toba::solicitud()`.
- Scripts `*_test.php` sin PHPUnit (`php/testing/seguridad/sesion_cookies_test.php`, `php/nucleo/modern/tests/*`, `modern/compat/ef-ids/EfIdGenerationTest.php`, `proyectos/toba_referencia/test/info/CatalogoItemsBaseTest.php`): no extienden TestCase, son `php archivo` con exit code. No se corren con PHPUnit.

## 3.5 PHPUnit REST de `proyectos/toba_referencia` (`modern/phpunit/run_phpunit.sh`, 2026-12-04)

Resultado: **9/9 pruebas pasan en baseline v3.5.2 y en candidato `modernization/integration` (`50376ffc4`)**, con la misma config de `servidor.ini`. Baseline tal cual (sin clave `autenticacion`) falla por config preexistente. Regresiones del candidato: 0.

Runner: imagen `siu-toba-phpunit:local` (`modern/phpunit/Dockerfile`, base `php:8.3-cli`). PHPUnit 7.5.20 vive en `/opt/phpunit` dentro de la imagen; no entra en el repo ni en `composer.lock`.

Parches de harness (solo imagen y runner; tests y producto sin tocar, igual para ambos lados):
- `modern/phpunit/phpunit-harness-bootstrap.php`, pasado con `--bootstrap`: carga el bootstrap de consola del suite y crea la solicitud REST simulada (`toba_solicitud_servicio_rest` en `toba_nucleo::$solicitud`, el mismo paso que `toba_nucleo::acceso_rest()`). Resuelve `toba::solicitud()` null (`toba_logger_ws.php:43`).
- PHPUnit 7.5 declara `Framework/MockObject/Builder/Match`; `match` es palabra reservada desde PHP 8.0, y cualquier mock fallaba con ParseError en `InvocationMocker.php:85`. En la copia de la imagen se renombra a `MatchBuilder` (archivo y referencias), se regenera el classmap y un guard de `Dockerfile` falla si queda alguna ocurrencia.
- Parches previos de la imagen: alias `PHPUnit_Framework_TestCase` (`phpunit-compat.php`) y caso `<var>` de `Util/Configuration.php` (`$GLOBALS`).

Config: la clave `autenticacion` es obligatoria en baseline v3.5.2 (`toba_rest.php:178`). Para comparar con la misma config se agrega `autenticacion = basic` a `servidor.ini` de AMBOS lados (variante `-autent`).

Corrida `20261204091200-3626665` (9 pruebas: `recurso_personasTest` 7, `recurso_deportesTest` 1, `recurso_juegos_de_mesaTest` 1):

| Lado | Config | Resultado PHPUnit | Causa |
|---|---|---|---|
| baseline v3.5.2 (`acb20a865`) | tal cual | 0 pasan, 5 error, 4 omitidas por dependencia | `No se encuentra definido el parametro solicitado` (clave `autenticacion`, `toba_rest.php:178`). Preexistente en baseline |
| baseline v3.5.2 | + `autenticacion = basic` | OK (9 tests, 45 assertions) | - |
| candidato `modernization/integration` (`50376ffc4`) | tal cual | OK (9 tests, 45 assertions) | - |
| candidato | + `autenticacion = basic` | OK (9 tests, 45 assertions) | - |

Pruebas (9/9 en las tres corridas OK): personas `testGetList`, `testGetListFiltro`, `testPost`, `testGet404`, `testPUT`, `testPUTError`, `testDelete`; deportes `testGetList`; juegos_de_mesa `testGetList`. Sin skips ni incompletas.

Clasificacion:
- Fallo baseline tal cual: preexistente en baseline (config), no regresion. Con la clave, baseline pasa.
- Regresiones del candidato: 0. Candidato sin cambios de codigo en esta entrega (no hubo regresion que arreglar).
- Historia de la sesion (no es resultado): antes del bootstrap el candidato fallaba con `toba::solicitud()` null; con el bootstrap llego a `ParseError` de `Match` en PHPUnit 7.5 (ver arriba). Ambos bloqueos eran del harness, no del producto.

Sin lectura de frame: es un test de API, no hay captura visual. Artefactos: `.artifacts/phpunit/20261204091200-3626665/` (`out-<lado>/phpunit.txt`, `out-<lado>/junit.xml`, `RESULTADOS.txt`).
Artefactos: `.artifacts/phpunit/20261204042047-1520874/` (`out-<lado>/phpunit.txt`, `out-<lado>/junit.xml`, `RESULTADOS.txt`). Sin lectura de frame: es un test de API, no hay captura visual.

### 3.5 Fingerprint SQL/esquema, baseline v3.5.2 vs candidato (2026-12-04)

- Script: `modern/diff/sql/run.sh` (versionado en este commit). Corrida final `20261204042531-1566104`, salida `.artifacts/sqldiff/20261204042531-1566104/` del worktree `SIU/modern/.worktrees/integration` (`RESULTADOS.txt`, `diff-A.txt`, `diff-B.txt`).
- Lados: baseline `v3.5.2` (`acb20a865`) y candidato `HEAD` del worktree `SIU/modern/.worktrees/integration` (`50376ffc4`, rama `modernization/integration`). No es el HEAD de este repo (`d55c05530`, `modernization/harness-compat`). `composer.lock` identico en ambos (sha256). Sin cambios en `php/modelo/ddl` entre `v3.5.2` y el candidato.
- Postgres 18 propio `toba-sqldiff-pg-20261204042531-1566104` en `127.0.0.1:7742`, borrado al salir (trap). Imagen PHP del instalador: `siu-toba-baseline:3.5.2`. Bajo `.artifacts/heavy.lock` (`flock -w 1800`).
- Fingerprint por seccion: `pg_dump -s` normalizado (sin cabeceras de fecha ni `\restrict`), conteo y md5 de filas por tabla, secuencias, relacl, indices y constraints.
- Normalizacion (no oculta datos): se excluyen del md5 de filas las columnas `timestamp` (`creacion`, `validez`: `DEFAULT current_timestamp` / `now()`) y `apex_usuario.clave` (hash `toba_hash` con sal de `random_bytes(16)`, distinta en cada instalacion por diseno). Las columnas excluidas se listan en el fingerprint (`# columnas excluidas del md5`) y se comparan sus nombres.
- Corridas descartadas, para trazabilidad: `20261204042308-1538769` (sin normalizar; 6 lineas distintas en `apex_instancia`, `apex_revision`, `apex_usuario`: timestamps) y `20261204042417-1552031` (con timestamps normalizados; 2 lineas distintas en `apex_usuario`: el hash de `clave`). Ambas se clasificaron como REGRESION por el script hasta que se identifico la causa.

Resultado de la corrida final (`VEREDICTO`):

| Fase | Alcance | Fingerprint base = candidato | Lineas distintas | Veredicto |
|---|---|---|---|---|
| A | DDL `php/modelo/ddl` (`pgsql_a*`, `pgsql_t*`, LATIN1) + fixture sintetico, esquema `public` | `d5224e36...` | 0 | IDENTICO |
| B | `bin/toba instalacion instalar` no interactivo + `proyecto cargar -p toba_referencia`, esquema `desarrollo` | `ebda3f37...` | 0 | IDENTICO |

Metricas de esquema (base y candidato iguales):
- A (public): 136 tablas, 1297 columnas, 155 indices, 904 constraints, 55 secuencias, 7 filas (filas en tablas con datos del fixture).
- B (desarrollo): 122 tablas, 1215 columnas, 139 indices, 830 constraints, 46 secuencias, 952 tablas con md5 de filas, 9076 filas. Proyectos cargados: `toba`, `toba_editor`, `toba_referencia`, `toba_usuarios`.
- Gates: instalacion y `proyecto cargar` con exit 0 y sin `ERROR` en log; `apex_proyecto` presente en ambos lados.

Denominador y clasificacion:
- Denominador SQL: objetos del esquema que genera el DDL del framework (A y B). `vendor/` (23821 unidades PHP) y `php/3ros/` no tienen objetos de base de datos propios: 0 objetos SQL de vendor/3ros comparados (0 / 0).
- Los objetos de esquema no se suman a los 132 simbolos PHP verificados de 3.4 (son otra unidad y mezclarlas inflaria el porcentaje). Porcentaje PHP sin cambio.
- Clasificacion: IDENTICO en A y B. Divergencia intencional: 0 (`modern/diff/sql/INTENCIONAL.txt` sin patrones, porque no hay diferencias que justificar). Regresiones: 0.
- Limite: la igualdad de `apex_usuario.clave` no se verifica a nivel byte. Se verifica que el archivo `toba_hash.php` es identico y que la sal es aleatoria. Verificar que ambos hashes validan la misma contrasena queda NOT_RUN.

### 3.6 Corpus completo ABI, php/nucleo + php/lib + php/modelo (2026-12-04, iteracion 3) — SUPERSEDIDO por 3.7

> SUPERSEDIDO por 3.7. Las cifras de esta seccion (6076 "verificados", 14.12%, 31.62%, 36.09%) contaban como verificados los archivos sin cambio de bytes entre v3.5.2 y el candidato. Esos archivos son identicos por construccion y no son evidencia de paridad. Se conservan solo como trazabilidad.

Antes (corte 3.4): 132 simbolos verificados sobre 43046 (0.307%); 132 / 19214 sin vendor (0.687%).

- Corrida: `modern/diff/abi/run.sh` con `cases.tsv` de 462 archivos (generados por `gen_cases.sh` desde git: `v3.5.2` = `acb20a865` y candidato `HEAD` = `50376ffc4`). Alcance: `php/nucleo` (incluye `php/nucleo/lib/rest`, no existe `php/rest` de primer nivel), `php/lib`, `php/modelo`. Imagen `siu-toba-php83:local`, `--network none`, raiz en solo lectura, bajo `heavy.lock`.
- Sonda: `abi_probe.php` ahora autocarga clases con el mapa `classmap.sh` (sin precargas manuales) y marca como `NO_EVALUABLE` los defaults que dependen de clases ausentes, en vez de abortar.
- Resultado por caso: 432 identico, 14 DISTINTO, 16 ambos_fallan_igual (462).
- Regresiones de ABI (firmas quitadas o cambiadas en el candidato): **0**. Todas las diferencias son agregados (`diff_firmas.sh`).
- DISTINTO (14):
  - Documentados en MODIFICACIONES.md (divergencia intencional, aditiva): `sesion_handler_base`, `abi_modelo_info_toba_catalogo_items_base`, `abi_modelo_personalizacion_recuperador_toba_recuperador`, `abi_nucleo_componentes_interface_toba_ei_calendario`, `abi_nucleo_lib_salidas_toba_imagen_captcha_empty`, `abi_nucleo_lib_salidas_toba_vista_xslfo`, `abi_nucleo_toba_solicitud` (7).
  - Documentado, arreglo del candidato: `abi_modelo_toba_modelo_proyecto`. El baseline falla al cargar (`SIUToba\rest\seguridad\proveedor_autenticacion` no encontrada por `toba_modelo_mocks_rest.php`); el candidato carga con exit 0 (1).
  - Agregado sin documentar: `abi_modelo_lib_testing_unitario_toba_test_lista_casos` agrega el metodo `get_descripcion_caso`. Aditivo; falta la entrada en MODIFICACIONES.md (1).
  - Solo en candidato (`AUSENTE` en baseline): `abi_nucleo_modern_DI_Contenedor`, `abi_nucleo_modern_DI_ErrorContenedor`, `abi_nucleo_modern_cargador` (3).
  - Ambos lados fallan con salida distinta por dependencia externa no montada en la sonda (PHPUnit/SimpleTest): `abi_modelo_lib_testing_unitario_toba_test`, `abi_modelo_lib_testing_selenium_toba_test_selenium` (2). No comparables todavia.
- AMBOS_FALLAN_IGUAL (16, no comparables, mismo error en ambos lados): dependencias externas (`Securimage` en `toba_imagen_captcha`, `UnitTestCase`/`SimpleInvokerDecorator` en testing, `toba_test_reporter`) y dependencias del runtime de framework (`toba::solicitud()` en `toba_logger_ws`/`toba_logger_rdi`, `toba_escapador`, `rest_test_case`, `toba_usuarios_rest_*`, `toba_rest_logger`, `toba_modelo_mocks_rest`). Tambien `toba_generador_sentencias_postgres7`: la interfaz `toba_generador_sentencias` no esta declarada en ningun `.php` de `php/` (defecto de origen, igual en ambos).
- Simbolos verificados por firma identica o aditiva (todo simbolo del baseline presente sin cambio): **478 clases** y **5574 metodos** (`symbols.json` unidad: clases y metodos). Los 7 clases y 101 metodos de 3.4 quedan incluidos.
- Total verificado nuevo: 24 (CLI+endpoints, 3.3) + 478 + 5574 = **6076**.
  - Sobre 43046: 6076 / 43046 = **14.12%** (antes 0.307%).
  - Sobre 19214 (sin vendor ni modern): 6076 / 19214 = **31.62%** (antes 0.687%).
  - Sobre framework propio (19214 menos `php/3ros`, 2379 unidades = 242 clases + 2137 metodos): 6076 / 16835 = **36.09%**. Advertencia: el porcentaje sube sobre todo por el alcance del corpus (nucleo/lib/modelo), no por cobertura de todo el framework; el resto de `php/` (consola, convenciones, instalacion, contrib, `toba_autoload.php`) sigue sin medir.
- Denominador separado (desde `symbols.json`):

| Area | Clases | Metodos | Verificados en esta corrida |
|---|---|---|---|
| framework propio (php/ sin 3ros) | 605 | 6554 | parcial (solo nucleo, lib, modelo) |
| `php/3ros` (terceros dentro de php/) | 242 | 2137 | 0 (fuera de paridad de producto) |
| `vendor/` (Composer) | 3069 | 20502 | 0 (fuera de paridad de producto) |

  Control: `php/` = 847 clases / 8691 metodos = 605+242 y 6554+2137.

#### 3.6.1 CLI, casos nuevos

- Agregados 5 casos a `modern/diff/battery/cli.tsv`: c12 `base --help`, c13 `base`, c14 `doc`, c15 `toba`, c16 `comando_inexistente`.
- **NOT_RUN**: la bateria CLI corre solo dentro de `side.sh` (PostgreSQL propio, `composer install`, instalacion completa). No se ejecuto en esta entrega. Los casos no suman a verificados.

### 3.7 Recalculo ABI y CLI c12-c16 (2026-12-04, iteracion 4)

#### 3.7.1 ABI: corpus de 3501 casos (`modern/diff/abi/run.sh`, `cases_full.tsv`)

- Candidato `a2ca592b7` (HEAD de `SIU/modern/.worktrees/integration`, rama `modernization/integration`); baseline `v3.5.2` = `acb20a865`. Sonda `abi_probe.php` con `classmap.sh` (arbol propio y `vendor/` del lock). Imagen `siu-toba-php83:local`, `--network none`, raiz en solo lectura, bajo `flock .artifacts/heavy.lock`.
- Alcance del corpus: `php/nucleo` 212 archivos, `php/lib` 48, `php/modelo` 202, `php/3ros` 155, `vendor/` 2884. Total 3501.
- Ejecucion en 12 tandas de 300 casos (la ultima 201) para no pasar el limite de 590 s. Corridas validas en `SIU/modern/.worktrees/integration/.artifacts/abi/`: `20261204102158-322494`, `…103317-578640`, `…103644-653171`, `…104007-728477`, `…104304-799429`, `…104554-869819`, `…104834-936320`, `…105056-999012`, `…105405-1068460`, `…105722-1139498`, `…105957-1205420`, `…110306-1274261`. Las corridas `…102444`, `…102734`, `…103024` quedaron incompletas (timeout 170 s de la primera pasada) y no se usan.
- Clasificacion (`run.sh` + `diff_firmas.sh`):

| Clasificacion | Casos | Nota |
|---|---|---|
| identico (JSON igual en ambos lados) | 1700 | ver 3.7.3 sobre que significa "igual" |
| aditivo (JSON distinto, 0 firmas quitadas) | 12 | 8 en `php/nucleo`, 4 en `php/modelo`; 3 son clases nuevas del candidato (`DI\Contenedor`, `DI\ErrorContenedor`, `cargador`) |
| quitado_o_cambiado | 0 | regresion de ABI: ninguna |
| ambos_fallan_igual (la sonda no carga el archivo en ninguno de los dos lados) | 1782 | 1720 clase/interfaz/trait no encontrada; 17 sintaxis PHP 8 (`{}` para offset); 15 include ausente; 30 otros |
| DISTINTO sin JSON | 7 | 6 ejemplos de `vendor/rospdf` (salida no determinista: `CreationDate`, color aleatorio, nombre temporal de imagen, compresion); 1 `toba_modelo_proyecto`: base falla al cargar (`SIUToba\rest\seguridad\proveedor_autenticacion` no encontrada), candidato carga (arreglo del candidato) |

- Total: 1700 + 12 + 0 + 1782 + 7 = 3501.
- Por alcance (identico / aditivo / ambos fallan / DISTINTO sin JSON): `php/nucleo` 194 / 8 / 10 / 0; `php/lib` 47 / 0 / 1 / 0; `php/modelo` 196 / 4 / 1 / 1; `php/3ros` 101 / 0 / 54 / 0; `vendor/` 1162 / 0 / 1716 / 6.

#### 3.7.2 CLI c12-c16 (`modern/diff/side.sh` con `battery/cli_c12_c16.tsv`)

- Lado baseline `v3.5.2` (`acb20a865`) y lado candidato `a2ca592b7`. Cada lado: PostgreSQL 18 propio (`siu-diff-c12base-pg` puerto 7551; `siu-diff-c12cand-pg` puerto 7552), `composer install` del lock en contenedor (rc 0 en ambos), `instalacion instalar` (rc 0 en ambos), `proyecto cargar -p toba_testing` y `-p toba_referencia` (rc 0 en ambos). `06-install.log` sin `ERROR` en ambos lados. Bajo `flock .artifacts/heavy.lock`.
- Artefactos (modern): `.artifacts/cli5/c12base-run4-20261204111801/` y `.artifacts/cli5/c12cand-run4-20261204111801/` (`raw/cli/cNN.{stdout,stderr,exit}`, `SUMMARY.txt`).
- Resultado: c12 `base --help`, c13 `base`, c14 `doc`, c15 `toba`, c16 `comando_inexistente`: **exit 0 en ambos lados**, stderr vacio en ambos, stdout igual salvo la linea `TIEMPO`. c16 sale con exit 0 e imprime `ERROR: El COMANDO 'comando_inexistente' no existe.` en ambos lados (comportamiento preexistente de la base, no regresion).
- Cambios en el harness (`modern/diff/side.sh`): (a) `HTTP_TSV`, `CLI_TSV` y `UNIT_TXT` permiten elegir la bateria (los valores por defecto no cambian); (b) `instalar` pasa `--alias-nucleo toba --schema-toba desarrollo`; (c) `proyecto cargar` pasa `-a 1`. Sin (b) y (c), el candidato aborta por EOF de stdin (ver 3.7.4). Estos flags pasan a usarse tambien en las corridas completas del diferencial.
- NOT_RUN en esta entrega: la bateria HTTP y `toba test automaticos` no se ejecutaron (`HTTP_TSV=/dev/null UNIT_TXT=/dev/null`). Los 5 casos no suman a los simbolos verificados.

#### 3.7.3 Recalculo de denominadores y verificados

Denominadores (desde `modern/inventory/symbols.json`, agrupados por ruta del archivo):

| Area | Clases | Metodos | Verificados (firma) | Nota |
|---|---|---|---|---|
| framework propio (`php/` sin `php/3ros`) | 605 | 6554 | 16 clases y 382 metodos | solo archivos con cambio de bytes; ver abajo |
| `php/3ros` | 242 | 2137 | 0 | 0 archivos cambiados; fuera de paridad de producto |
| `vendor/` | 3069 | 20502 | 0 | mismo arbol en ambos lados; fuera de paridad de producto |
| total `symbols.json` | 5968 | 35252 | | denominador del 0.98% |

- "Verificado" = firma publica igual en el candidato y en la base, con el archivo cambiado entre tag y candidato. Archivos cambiados en `php/nucleo`, `php/lib`, `php/modelo`: 22 (16 + 6). Tres no tienen clases ni interfaces y no entran al corpus (`php/nucleo/lib/interface/toba_ei.php`, `php/nucleo/modern/tests/CargadorTest.php`, `php/nucleo/modern/tests/ContenedorTest.php`). Dieciocho entran con salida en ambos lados: 16 clases y 382 metodos en la base, 0 quitadas, 29 agregadas. El archivo `toba_modelo_proyecto.php` no carga en la base y se excluye.
- Porcentajes: 398 / 7159 = 5.56% (framework propio). 422 / 43046 = 0.98% (total, con 24 de 3.3). Las cifras de 3.4 (7 clases y 101 metodos) y de 3.6 (478 clases y 5574 metodos) no se suman: sus archivos no cambiaron.
- Por que `identico` no es evidencia: `php/3ros` y `php/lib` tienen 0 archivos cambiados (`git diff --name-only acb20a865 a2ca592b7`); `vendor/` se monta igual en ambos lados. Un resultado `identico` solo muestra que la sonda carga y vuelca el mismo JSON dos veces, no que el candidato conserve la firma.

#### 3.7.4 Divergencias de comportamiento vistas en la bateria CLI (no cubiertas por c12-c16)

- Con stdin en EOF y sin `--alias-nucleo` / `--schema-toba`, el candidato aborta `instalacion instalar` (rc 1): `Nombre del schema a usar (ENTER utilizar desarrollo):` y luego `Entrada estandar finalizada (EOF) antes de completar el dialogo`. La base toma el valor por defecto y termina con rc 0 (`TIEMPO` y `OK` en el log).
- Lo mismo en `proyecto cargar` (dialogo de alias de apache en `toba.conf`): el candidato aborta con EOF, la base continua.
- Origen: commit `dcfcf1334` del candidato ("consola: EOF de stdin termina con exit 1"), intencional para evitar bucles de CPU en dialogos. `MODIFICACIONES.md` del candidato no documenta este cambio: buscando `EOF`, `stdin`, `schema-toba`, `alias-nucleo` y `dialogo_simple` no hay entrada (la unica coincidencia cercana es `--no-interactive`, linea 79). Decision pendiente: documentarlo como divergencia intencional o restaurar el default.

#### 3.7.5 Documentacion de `get_descripcion_caso`

- Ya estaba en el candidato: commit `a2ca592b7` (`MODIFICACIONES.md`, seccion `toba_test_lista_casos.php`, metodo nuevo aditivo). Este era el "agregado sin documentar" de 3.6; queda resuelto.

#### 3.7.6 Push

- NOT_RUN: no se hizo `git push origin modernization/harness-compat`. La orden tenia "Sin push" y, en el mismo texto, el paso de push; el CLAUDE.md de siu-modernization tambien prohibe push. Commit local en `modernization/harness-compat`, sin push. Decision del coordinador.

## Pendiente

- Esquema: hecho (3.5). Auth y personalizacion contra candidato: NOT_RUN.
- ABI: lectura de cuerpos de metodo y comportamiento: NOT_RUN (la sonda mide firmas). Clases de `php/3ros` y `vendor/`: 0 verificados por diseno.
- Decidir la divergencia EOF del candidato (3.7.4) y documentarla o revertirla.
- Bateria HTTP y `toba test automaticos` con los flags nuevos de `side.sh`: NOT_RUN en esta entrega.
- `ErroresContratoTest.php` contra instalacion real: ejecutado (ver 3.3). REST completo: ContratoSwaggerTest y los tres `recurso_*Test` NOT_RUN (ver 3.3.1).
- Verificacion por simbolo: mapear tests y artefactos a simbolos de `symbols.json`.

### 3.8 Contratos REST contra Node, captura real de ambos lados (RUN_ID 20261205T131123)

Evidencia nueva: `modern/diff/rest/20261205T131123/` (`SUMMARY.tsv`, `DETALLE-normalizado.json`, `php/` y `node/` con bytes crudos por caso, `parity-rest.mjs`, `run.log`, `seed-personas.json` = fixture PG `referencia.ref_persona` y `ref_persona_juegos` volcado con psql).
Evidencia anterior, inmutable: `modern/diff/rest/20261205T095613/` (0 PASS / 26 DIFF / 0 BLOCKED).
PHP: baseline `siu-toba-baseline:3.5.2` con `php -S` + router, app sintetica `siu-par-app`, PG sintetico `siu-par-pg`. Auth `basic` con `parrest` de `servidor_usuarios.ini` (sintetico).
Node: `packages/rest` (`src/app.ts`, `auth.ts`, `ruteador.ts`, `filter.ts`, `personas-adapter.ts`, `validation.ts`), servido por `src/cli.ts` con repositorio en memoria sembrado desde `seed-personas.json`.

Normalizacion explicita (minima, identica a la corrida anterior salvo los puntos 4 y 5):
1. status exacto; cabeceras `Content-Type` (media), `Cantidad-Registros`, `WWW-Authenticate` (presencia), `API-Version`, lineas malformadas.
2. cuerpo JSON canonico (claves ordenadas); `id` enmascarado como `<ID>` (numero o cadena numerica; PHP devuelve el id de insercion como cadena).
3. ids de POST propios de cada lado (captura del id devuelto).
4. (nuevo) respuestas 204: cuerpo normalizado a vacio; PHP escribe `""` y Toba no define contenido para 204.
5. (nuevo) `descripcion` de rest_error compara la ruta real del recurso en el contenedor PHP (`/app/proyectos/toba_referencia/php/rest/personas/recurso_personas.php`), que el Node recibe por configuracion; no se enmascara.

Resultado: **26 contratos comparados, 26 PASS, 0 DIFF, 0 BLOCKED** (`TOTAL 26 PASS 26 DIFF 0`).

| Contrato | Casos | Veredicto | Evidencia |
|---|---|---|---|
| autenticacion | C01-C03 | PASS | sin credencial y credencial mala: 401 + `WWW-Authenticate` + cuerpo `{"mensaje":"autenticaci�n cancelada"}`; credencial valida: 200 |
| paginado_headers | C04-C05 | PASS | 200, `Cantidad-Registros` 2, `API-Version` v1.0 |
| filtros_listado | C06 | PASS | `nombre=contiene;Hor` devuelve 1 fila (ILIKE con comodines `%`/`_` del PHP) |
| errores_listado | C07-C08 | PASS | C07 400 con cuerpo rest_error; C08 `limit=abc` 200 (limit no numerico se ignora) |
| serializacion_recurso | C09, C12, C13, C18 | PASS | 200; `/personas/confoto` y `/juegos` identicos |
| errores_recurso | C10, C11, C21, C23, C24 | PASS | 404 con `No se pudo encontrar el recurso en el servidor` |
| escritura | C14-C17, C19, C20, C22 | PASS | 201 `{"id":"<ID>"}`, 400 validacion (cuerpo `errores`), 204 sin cuerpo |
| errores_ruta | C25, C26 | PASS | PHP 500 `No se encuentra el metodo get_zzz_list` / `patch_list` con `Error Interno en el servidor:`; Node identico |

Lectura: no quedan divergencias en los 26 casos capturados. La linea `Error Inesperado` malformada descrita en `toba_nucleo::echoErrorFormatoJson` no aparece en ninguna captura (solo existe en el codigo fuente); no esta portada como caso y queda sin verificar en vivo.
Siguiente paso: capturar el camino `\Error` de PHP (cuerpo escalar JSON en POST) para verificar `echoErrorFormatoJson` en vivo.

