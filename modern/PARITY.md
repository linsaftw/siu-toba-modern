# Paridad verificada: SIU-Toba baseline vs candidato

Fecha: 2026-12-03. Baseline: `6219e6127` (v3.5.2 + compat) y v3.4.3 (`e7efa797e`, con parche de compat sin commit). Candidato: `modernization/integration` = `2b2113442` (HEAD del worktree `siu-toba-wt-integration`, 2026-12-04; el valor anterior `191fb6547` queda obsoleto).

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

- Corrida: `modern/diff/cli/run.sh` sobre el worktree `siu-toba-wt-integration` (rama `modernization/integration`, candidato con cambios sin commitear de esa sesion) contra `v3.5.2` (`git archive`). Imagen: `siu-toba-php83:local`. Bajo `.artifacts/heavy.lock`.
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

Runner: imagen `siu-toba-phpunit:local` (`modern/phpunit/Dockerfile`, base `php:8.3-cli`). PHPUnit no entra en el repo ni en `composer.lock`: vive en `/opt/phpunit` dentro de la imagen. Version PHPUnit 7.5.20 sobre PHP 8.3.37 con `--ignore-platform-req=php`: los tests heredan `PHPUnit_Framework_TestCase` y su `setUp()` sin tipo de retorno no es compatible con PHPUnit 8+. Parches solo en la copia de la imagen: alias `PHPUnit_Framework_TestCase` (`phpunit-compat.php`) y anulacion del caso `<var>` de `Util/Configuration.php` (referencia a `$GLOBALS`, prohibida desde PHP 8.1). PHPUnit 7.5.x tiene el advisory PKSA-z3gr-8qht-p93v: se instala con `--no-security-blocking` solo en esta imagen de prueba, sin servir su vendor por web.

Gates: instalacion y `proyecto cargar toba_referencia` OK en ambos lados (sin `ERROR` en log, `apex_proyecto` presente). Postgres 18 propio en `127.0.0.1:7751`. Fuentes: baseline `v3.5.2` (`acb20a865`), candidato `modernization/integration` (`50376ffc4`), por `git archive`; vendor = copia del worktree con `composer.lock` identico (sha256).

Corrida `20261204042047-1520874`, 9 pruebas (personas 7, deportes 1, juegos_de_mesa 1):

| Lado | Config | Pasan | Errores | Omitidas (dependencia) | Causa del error |
|---|---|---|---|---|---|
| baseline v3.5.2 | tal cual | 0 | 5 | 4 | `No se encuentra definido el parametro solicitado` (clave `autenticacion` obligatoria, `toba_rest.php:178`) |
| baseline v3.5.2 | + `autenticacion = basic` en `servidor.ini` | 0 | 5 | 4 | `htmlentities(): Passing null` deprecado en PHP 8.3 (`toba_http.php:99`), convertido a error por PHPUnit |
| candidato | tal cual | 0 | 5 | 4 | `Call to a member function get_id() on null` (`toba_logger_ws.php:43`, `toba::solicitud()` null en consola) |
| candidato | + `autenticacion = basic` | 0 | 5 | 4 | igual que candidato tal cual |

Clasificacion:
- 0/9 pasan en ambos lados. Ninguna prueba REST por PHPUnit queda verde todavia.
- Regresiones nuevas: 0. Las mismas 9 pruebas fallan en ambos lados. El candidato supera los dos bloqueos del baseline (clave `autenticacion` obligatoria y `htmlentities(null)` en PHP 8.3, ver `php/nucleo/lib/toba_http.php` y `toba_rest.php` en el diff) y llega a un bloqueo posterior.
- Preexistente compartido: `php/nucleo/lib/toba_logger_ws.php` es identico en `v3.5.2` y en el candidato. El fallo viene del contexto de consola de la suite (sin request HTTP). El baseline lo alcanzaria igual al quitar su bloqueo de config. Pendiente: contexto de request para `rest_test_case` (no se edita el test ni el producto en esta entrega).
- Hallazgo del runner: `php-unit.xml` con `<directory>.</directory>` ejecuta tambien los `*Test.php` sueltos de la rama candidato (`info/CatalogoItemsBaseTest.php`, `rest/ErroresContratoTest.php`, `rest/ContratoSwaggerTest.php`). Son scripts con exit code, no clases PHPUnit: PHPUnit los incluye, imprime `0 pruebas, 0 fallas` y sale 0, lo que enmascara el resultado. Por eso el runner pasa el directorio `rest/personas`. PHPUnit acepta un solo argumento de archivo o directorio.
- `php/testing/` no existe en este repo. Los `*_test.php` sueltos listados en el bloque de pendientes no extienden TestCase y no se corrieron.

Artefactos: `.artifacts/phpunit/20261204042047-1520874/` (`out-<lado>/phpunit.txt`, `out-<lado>/junit.xml`, `RESULTADOS.txt`). Sin lectura de frame: es un test de API, no hay captura visual.

### 3.5 Fingerprint SQL/esquema, baseline v3.5.2 vs candidato (2026-12-04)

- Script: `modern/diff/sql/run.sh` (versionado en este commit). Corrida final `20261204042531-1566104`, salida `.artifacts/sqldiff/20261204042531-1566104/` del worktree `siu-toba-wt-integration` (`RESULTADOS.txt`, `diff-A.txt`, `diff-B.txt`).
- Lados: baseline `v3.5.2` (`acb20a865`) y candidato `HEAD` del worktree `siu-toba-wt-integration` (`50376ffc4`, rama `modernization/integration`). No es el HEAD de este repo (`d55c05530`, `modernization/harness-compat`). `composer.lock` identico en ambos (sha256). Sin cambios en `php/modelo/ddl` entre `v3.5.2` y el candidato.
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

## Pendiente

- Esquema: hecho (3.5). Auth y personalizacion contra candidato: NOT_RUN.
- `ErroresContratoTest.php` contra instalacion real: ejecutado (ver 3.3). REST completo: ContratoSwaggerTest y los tres `recurso_*Test` NOT_RUN (ver 3.3.1).
- Verificacion por simbolo: mapear tests y artefactos a simbolos de `symbols.json`.
