# Parche de compatibilidad PHP 8.3 del harness upstream (toba test automaticos)

Rama: `modernization/harness-compat`. Parche de referencia: `.artifacts/harness-compat.patch`
(aplicado tambien al worktree `../siu-toba-worktrees/v3.4.3` sin commit, para medir el baseline).

## Alcance

Solo runner de tests y base de casos. No se toca `php/3ros/`, ni logica de producto, ni
assertions. Ningun test se borro, se relajo ni se marco como esperado. Cada shim conserva la
semantica del assert original; donde no hay equivalencia clara se indica.

## Shims aplicados

| Archivo | Problema en PHP 8.3 / SimpleTest 1.3.0 | Shim |
|---|---|---|
| `proyectos/toba_testing/php/testing/test_toba.php` | `run(&$reporter)` incompatible con `SimpleTestCase::run($reporter)` (fatal al cargar) | firma `run($reporter)`; el cuerpo es identico |
| `proyectos/toba_testing/php/testing/test_objetos/test_dt_clave_simple.php` | `dump($mensaje="Info")` incompatible con `dump($variable, $message=false)` | se agrega `$message=false` opcional; cuerpo identico |
| `proyectos/toba_testing/php/testing/test_toba.php` | `assertExpectation()` no existe en SimpleTest 1.3 (paso a `assert()`) | metodo que delega en `assert()` (misma semantica) |
| `proyectos/toba_testing/php/testing/test_toba.php` | `EqualArrayExpectation` usaba constructor estilo PHP4 (`function EqualArrayExpectation`): en PHP 8 no es constructor y `_value` quedaba null (TypeError en `array_key_exists`) | renombrado a `__construct` y `parent::__construct($message)` |
| `php/modelo/lib/testing_unitario/toba_test.php` | mismo `assertExpectation` y ctor PHP4 de `SimpleExpectation` | igual que arriba |
| `php/modelo/lib/testing_unitario/toba_test_lista_casos.php` | `call_user_func(array($c,'get_descripcion'))` sobre metodo no estatico es Error en PHP 8 | `get_descripcion_caso()`: estatico directo; no estatico sobre `new $clase()` |
| `proyectos/toba_testing/php/testing/test_toba.php` y `php/modelo/.../toba_test.php` | un `Error` de PHP 7+ no es `Exception`: SimpleTest 1.3 no lo atrapa y el proceso entero moria en el primer caso roto | `createInvoker()` con `toba_invoker_errores` que reporta el Error como excepcion del caso (`exception()`), ejecuta tearDown y sigue |
| `proyectos/toba_testing/php/testing/test_toba.php` | `ejecutar_sql()` global llamada por test_objetos, inexistente en v3.4.3 y v3.5.2 | `function_exists` + alias a `ejecutar_fuente()` (SUPUESTO: la intencion es ejecutar SQL en la fuente por defecto) |
| `modern/scripts/baseline.sh` | las categorias se pasaban como `test_varios`; `-c` espera el id `varios` (sufijo) y devolvia 0 casos | `sed 's/^test_//'` sobre la lista |
| `modern/scripts/baseline.sh` | el instalador no genera la fuente `[desarrollo toba_testing perfil_datos]`; `toba::db()` lanza "BASE no definida" | tras `instalar`, se agrega esa seccion a `instalacion/bases.ini` (copia de la de toba_usuarios; schema `desarrollo`) |

## Lo que NO se arregla (fallos reales, se reportan)

- `php -l` falla en 9 archivos de `php/3ros/` (phpCAS `Autoload.php` por `__autoload()`;
  PHP_CodeSniffer por `$str{0}`). Son third-party, no se editan a mano (PLAN.md, seccion 3).
  No bloquean la suite.
- `hilo` y `hilo_version_test`: el mock `proyectos/toba_testing/php/testing/mocks/hilo_version_test.php`
  extiende la clase `hilo` (`nucleo/browser/hilo.php`), que no existe en v3.4.3 ni en v3.5.2.
  Los casos que llaman `mentir_hilo()` fallan con "Class hilo_version_test not found".
- Clases de producto/fixture que no existen en el arbol: `ef_editable_numero`,
  `ef_multi_seleccion`, `ef_editable_numero_porcentaje`, `asignador_objetos`, `permisos`.
- Archivo de fixture ausente: `proyectos/toba_testing/php/varios/extension_php/dr_prueba.php`.
- `toba_catalogo_items_base.php:133` `set_nivel()` sobre `false` (producto).
- `toba::db('instancia')` en `restaurar_estado` (tearDown): la fuente `instancia` no esta en bases.ini.
- Asserts reales que fallan: `test_migracion` (version 2.0.0rc-1 y 2.0.0 (alpha-2550)
  no validas), `test_parseo_etiquetas` (escape de `<`), `test_item` (1 vs 0).

## Limitaciones del runner (medidas)

- `toba test automaticos` devuelve exit 0 aunque haya Failures/Exceptions. El exit code NO sirve
  como gate. Un gate debe leer la linea `Test cases run: X/Y, Passes: P, Failures: F, Exceptions: E`.
- El baseline script corre `-c <cat>` con el id sin el prefijo `test_`.

## Resultados (medidos)

Logs: `.artifacts/3.5.2/07-<cat>.log` y `.artifacts/3.4.3/07-<cat>.log`. Resumen: `.artifacts/<tag>/SUMMARY.txt`.

| Categoria | v3.5.2: casos / pasados / fallados / excepciones | v3.4.3: casos / pasados / fallados / excepciones |
|---|---|---|
| varios | 4 / 51 / 3 / 8 | 4 / 51 / 3 / 8 |
| objetos | 5 / 28 / 0 / 64 | 5 / 28 / 0 / 159 |
| items | 2 / 6 / 0 / 8 | 2 / 6 / 0 / 8 |
| administrador | 6 / 15 / 0 / 25 | 6 / 15 / 0 / 25 |
| ef | 5 / 0 / 0 / 19 | 5 / 0 / 0 / 19 |
| todas | 22 / 97 / 4 / 123 | 22 / 97 / 4 / 218 |

Nota: en v3.4.3 `objetos` cuenta 159 excepciones frente a 64 en v3.5.2 con las mismas clusters
de causa (DBA, dr_prueba, hilo). La diferencia de conteo no esta explicada.
Lint: 9 archivos BAD en ambos tags (ver `.artifacts/<tag>/04-lint.log`).

## Parches usados por el diferencial (`modern/diff/compat/`)

El diferencial (`modern/diff/side.sh`) aplica sobre cada copia de `git archive <ref>` solo los parches de signatura minimos que hacen correr la suite a ambos lados por igual. No incluye los shims de la tabla anterior (`toba_invoker_errores`, alias de `ejecutar_sql`, `assertExpectation`, ctor PHP4): esos cambian la ejecucion y no se aplican al diferencial. Cada parche es un diff unificado contra el commit `v3.5.2`.

| Parche | Cambio | Equivalencia |
|---|---|---|
| `test_toba-php83.patch` | `run(&$reporter)` -> `run($reporter)` | mismo cuerpo; objeto pasado por identificador |
| `toba_test_lista_casos-php8.patch` | `call_user_func(array($c,'get_descripcion'))` -> `get_descripcion_caso()` con `ReflectionMethod` | los `get_descripcion()` devuelven un literal |
| `test_dt_clave_simple-php8.patch` | `dump($mensaje="Info")` -> `dump($mensaje="Info", $message=false)` | parametro opcional agregado; cuerpo identico |

Ademas, el diferencial prepone `auto_prepend_file` al servidor web para exponer `TOBA_DIR` en `$_SERVER` (equivalente a `SetEnv` de Apache). No altera la aplicacion.
