# Verificacion de regresiones reales (diferencial base vs integracion)

Fecha de corrida: 2026-12-03. Repo: `siu-toba-modern` (rama `modernization/harness-compat`, HEAD 6219e6127).

## Referencias comparadas

| Rol | Ref | Descripcion |
|---|---|---|
| base | `6219e6127` | `acb20a865` (v3.5.2 + hotfix) + parche de compatibilidad del harness PHP 8.3 (solo `php/modelo/lib/testing_unitario/*`, `proyectos/toba_testing/*`, `modern/`) |
| integ | `modernization/integration` = `191fb6547` | integracion de areas (19 commits sobre `acb20a865`, incluye el parche de compat) |

Nota: la corrida anterior usaba `integ` en `293b1f737` (sin los parches de compat) y base `v3.5.2` sin compat. Esa comparacion no era valida: el lado base terminaba en un `Fatal error` (`toba_clase_php::set_meta_clase()`) que solo el shim `toba_invoker_errores` del harness evita. Ver seccion "Diferencias observadas".

## Corridas del diferencial (`modern/diff/run.sh`)

| Stamp | base | integ | Resultado |
|---|---|---|---|
| 20261203T221453 | v3.5.2 (sin compat) | 293b1f737 (sin compat) | 208 comparados, 199 iguales, 9 distintos (8 `Last-Modified`, unit `todas` exit 255 vs 1) |
| 20261203T225734 | acb20a865 (sin compat) | 191fb6547 | 208 comparados, 206 iguales, 2 distintos (unit `todas` exit 255 vs 1 y log) |
| 20261203T230002 | 6219e6127 (acb20a865 + compat) | 191fb6547 | **208 comparados, 208 iguales, 0 distintos, 0 solo-lado** |

Capas de la corrida final: cli 33/33, db 8/8, http 155/155, unit 12/12.

## Clasificacion de cada diferencia observada

| # | Artefacto(s) | Diferencia | Clasificacion | Accion |
|---|---|---|---|---|
| 1 | `http/e01.post.headers`, `e04..e09.post.headers` (8 artefactos, corrida 221453) | cabecera `Last-Modified` con hora de pared | No determinismo documentado (hora de la peticion) | Normalizacion `Last-Modified: <LM>` en `modern/diff/normalize.sh`, documentada en `modern/diff/NORMALIZATION.md`. Presencia y orden de la cabecera siguen comparandose. |
| 2 | `unit/todas.exit` (255 vs 1) y `unit/todas.log` (corridas 221453 y 225734) | base muere con `Fatal error: Uncaught Error: Call to undefined method toba_clase_php::set_meta_clase()` en `test_reflexion.php:82` | Hardening del harness (no producto). El `Error` de PHP 7+ no lo atrapa SimpleTest 1.3; el shim `toba_invoker_errores` (commit 6219e6127) lo reporta como excepcion del caso y sigue | Base con compat (6219e6127): exit 1 en ambos lados, log identico. Resuelto por referencia correcta, no por cambio de producto. |
| 3 | `unit/*` (corrida 230002) | ninguna | Iguales | Ninguna |

## Candidatos a regresion revisados

Todos los errores de la suite aparecen identicos en base (6219e6127) e integracion (191fb6547). Ninguno es regresion introducida por la integracion. Se verifico contra `acb20a865` y `v3.4.3` con `git grep` / `git ls-tree`.

| Candidato | Evidencia en el codigo | Causa | Clasificacion | Accion |
|---|---|---|---|---|
| `ef_editable_numero`, `ef_multi_seleccion`, `ef_editable_numero_porcentaje`, `ef_editable` | `class ef_*` no existe en `acb20a865`, `v3.4.3` ni `191fb6547`. Existen `php/nucleo/componentes/interface/efs/toba_ef_editable.php`, `toba_ef_multi_seleccion.php` | Los tests usan nombres de clase anteriores al prefijo `toba_ef_` | Fallo preexistente del baseline (tests obsoletos) | No corregido: arreglarlo es editar el test/fixture. Registrado para la unidad de tests. |
| `toba_clase_php::set_meta_clase()`, `toba_clase_php::set_objeto()` | `function set_meta_clase` y `set_objeto` como metodo de `toba_clase_php` no existen en ninguna de las tres refs | Metodos llamados por `test_reflexion.php` y `test_elemento_toba.php` que no existen en el arbol | Fallo preexistente del baseline | No corregido (mismo motivo) |
| `nucleo/browser/hilo.php` (y `hilo_version_test` mock) | `hilo.php` no existe en `acb20a865`, `v3.4.3` ni `191fb6547`. Fue eliminado por `62a865cff` ("Se elimina la carpeta nucleo/browser") | El mock `proyectos/toba_testing/php/testing/mocks/hilo_version_test.php` extiende una clase que ya no existe. No es autoload roto: el archivo fue borrado | Fallo preexistente del baseline (mock obsoleto) | No corregido |
| `toba_catalogo_items_base.php:133` `set_nivel()` sobre `false` | `ordenar_recursivo($raiz, 0)` con `$raiz = buscar_carpeta_inicial()` que puede devolver `false` cuando el catalogo no tiene carpeta inicial. Mismo codigo en base | Caso de borde de producto (catalogo sin raiz) ejercido por el test `test_arbol_denegar_permisos` | Preexistente en producto, no regresion. Se reporta como defecto latente | No corregido en esta pasada: cambiaria comportamiento de producto. Siguiente unidad: guard `if (! $raiz) return;` + test de regresion propio. |
| `asignador_objetos`, `permisos`, `dr_prueba.php` | ausentes en las tres refs | fixtures/clases del test inexistentes | Preexistente | No corregido |
| `DBA: La BASE solicitada no esta definida` (`desarrollo toba_testing perfil_datos`, `instancia`) | `bases.ini` generado por el instalador no trae la fuente; el harness la agrega en `baseline.sh` | Configuracion del harness | Preexistente y ya documentado en `COMPAT-HARNESS.md` | Sin cambio |

## Conclusion

- No se encontro regresion de producto introducida por la integracion `modernization/integration` respecto a `acb20a865` + compat. El diferencial queda 208/208 iguales.
- Las fallas de la suite son preexistentes en el baseline (tests y mocks que referencian clases o archivos que ya no existen) y se mantienen identicas en candidato.
- No se debilito ni se borro ningun test. No se toco `php/3ros/`.
- Riesgo registrado: el diferencial de `unit` no es un gate (categorias con 0/0 casos en el diferencial, exit 1 en ambos lados). La paridad de la suite se mide con `baseline.sh` (ver PARITY.md).

## Entrega 2026-12-04: contrato de errores REST (desviacion intencional, no paridad)

- Cambios en el candidato (sin commit al cerrar esta entrada, ver MODIFICACIONES.md): `php/nucleo/lib/toba_rest.php` (ruteador que traduce "No se encuentra el ..." a 404) y `proyectos/toba_referencia/php/rest/personas/deportes/recurso_deportes.php` (persona inexistente a 404).
- Estas dos rutas responden distinto del baseline v3.5.2 (200 y 500). Se registran como **divergencia intencional** segun contratos-api.md seccion 5. No cuentan como paridad identica.
- Diferencial CLI (`modern/diff/cli/run.sh`, 47 casos, corrida 20261204T021219): 47 iguales, 0 divergencias, 0 regresiones. No cubre REST.
- `ErroresContratoTest.php`: EJECUTADO contra instalacion real (Docker, postgres 18 propio, `modern/dropin/errores_contrato.sh`, run `20261204023204-546787`; ver PARITY.md 3.3).
  - Candidato `2b2113442`: 7 pruebas, 0 fallas, rc 0.
  - Baseline `v3.5.2` tal cual: rc 255, `Fatal error` en el primer pedido por la clave `autenticacion` sin default (`toba_rest.php:178`). 0 casos evaluados. Divergencia de codigo registrada en `MODIFICACIONES.md` (0c1cce28c).
  - Baseline `v3.5.2` + solo config `autenticacion = basic`: 7 pruebas, 2 fallas: persona inexistente 200 (esperado 404) y ruta inexistente 500 (esperado 404). Son las dos desviaciones intencionales, verificadas como divergencia esperada.
  - Sin lectura de frame ni de respuesta HTTP real fuera del test (no hay captura visual en esta entrega).
  - Cambio de contrato: el test de baseline depende de una copia del test del candidato (byte a byte, sha256 `e24edf45...`), no del tag.
- `ContratoSwaggerTest.php`: NOT_RUN. Instalacion OK en ambos lados, pero el test exige dos JSON Swagger de Guarani (argumentos) que no estan en el workspace; sale con exit 2 en baseline y candidato. Compara documentos, no codigo: no es un diferencial. Ver PARITY.md 3.3.1.
- `personas/*Test.php` (recurso_personas, recurso_deportes, recurso_juegos_de_mesa): EJECUTADO con PHPUnit 7.5.20 en imagen propia `siu-toba-phpunit:local` (`modern/phpunit/run_phpunit.sh`, run `20261204042047-1520874`, ver PARITY.md 3.5). Baseline `v3.5.2` (tal cual, y con `autenticacion = basic` en servidor.ini) y candidato `modernization/integration` (`50376ffc4`, tal cual y con la misma clave): 9 pruebas, 0 pasan, 5 errores, 4 omitidas por dependencia. Regresiones nuevas: 0. Bloqueo compartido: contexto de consola sin solicitud HTTP (`toba_logger_ws.php:43`, `toba::solicitud()` null). Codigo de producto no editado en esta entrega.

## Entrega 2026-12-04: PHPUnit REST personas, harness (corrige el bloqueo de la entrada anterior)

- Corrida `20261204091200-3626665` (`modern/phpunit/run_phpunit.sh`, ver PARITY.md 3.5): 9 pruebas `rest/personas` (personas 7, deportes 1, juegos_de_mesa 1).
  - Candidato `modernization/integration` (`50376ffc4`), tal cual y con `autenticacion = basic`: OK (9 tests, 45 assertions) en ambos casos.
  - Baseline `v3.5.2` con `autenticacion = basic`: OK (9 tests, 45 assertions). Baseline tal cual: 9 fallas por clave `autenticacion` obligatoria (`toba_rest.php:178`), preexistente en baseline.
  - Regresiones del candidato: 0. No hubo cambios de codigo de producto ni de tests.
- Causas del bloqueo anterior, resueltas solo en el harness:
  - `toba::solicitud()` null en consola (`toba_logger_ws.php:43`): `modern/phpunit/phpunit-harness-bootstrap.php` (pasado con `--bootstrap`) crea la solicitud REST simulada, el mismo paso que `toba_nucleo::acceso_rest()`.
  - ParseError "unexpected token match" en PHPUnit 7.5 bajo PHP 8.3 (`Framework/MockObject/InvocationMocker.php:85`, interfaz `Builder/Match`): en la copia de la imagen se renombra a `MatchBuilder` con guard en `modern/phpunit/Dockerfile`. Afecta a cualquier test con mocks, no solo REST.
- Sin captura visual (test de API). Sin lectura de frame.
