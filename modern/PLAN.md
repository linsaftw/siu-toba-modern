# PLAN de modernización del fork SIU-Toba (rama modernization/base)

Estado: plan únicamente. No se editó código. Base: tag v3.5.2 (rama `modernization/base`, árbol limpio al momento de relevar).
Fuentes: `siu-modernization/docs/SPEC.md` (4.1, 7), `docs/inventory/toba-baseline.md`, `licencia.txt`, `composer.json`, `docker-compose.yml`, `.gitlab-ci.yml`.

## 0. Hechos relevados del árbol

| Área de árbol | Archivos PHP | Nota |
|---|---|---|
| `php/nucleo/` | 212 | runtime, solicitudes web/REST/SOAP/consola, componentes, lib |
| `php/modelo/` | 207 | metamodelo, DDL, migraciones, instalación, REST/SOAP modelo |
| `php/3ros/` | 205 | terceros copiados (jpgraph, phpCAS, simplesamlphp, poidsy, PHP_CodeSniffer, phpDocumentor, cssparser, diff) |
| `php/lib/` | 50 | utilidades (toba_ini, toba_fecha, toba_sql, toba_encriptador, toba_svn, db/, reflexion/, registro/, puntos_montaje/) |
| `php/convenciones/` | 59 | sniffs de estilo propios |
| `php/consola/` | 23 | CLI interactivo GTK/consola |
| `php/instalacion/`, `php/contrib/` | 9 / 7 | instalación y extras |
| `src/SIUToba/` | 1 | extensión Arai (RegistryHooksProyectoToba) |
| `www/` | 2 PHP | assets (css, js, skins, img, swagger, firmador_pdf) |
| `bin/` | 2 PHP | launcher y comandos `toba` |
| `proyectos/` | - | toba_editor, toba_referencia, toba_testing, toba_usuarios, curso_intro |

Hallazgos verificados:
- Ningún archivo declara `strict_types`. 60 archivos usan `namespace`. Casi todo el código es procedural/clases legacy cargadas por `php/toba_autoload.php`.
- `composer.json` exige `php >=8.3`. SPEC 4.1 indica que Guaraní 3.23 usa Toba 3.4.x / PHP 8.1. Hay que verificarlo (ver decisión D1).
- `docker-compose.yml` usa `postgres:18` y `siudocker/php:8.3-web-v1.6.0`. La imagen PHP de referencia del entorno local es `php:8.3-cli` (pendiente de fijar por digest).
- Hits de riesgo (conteos por `rg -l`; la lista exacta se genera en la fase 0 de inventario): `md5(` en 8 archivos (p. ej. `php/lib/toba_encriptador.php`, `php/nucleo/lib/toba_hash.php`, `php/nucleo/lib/toba_firma_digital.php`); `unserialize(` en 5 archivos (incluido `php/nucleo/lib/toba_manejador_sesiones.php`); `eval(` en 3 archivos (incluido `php/nucleo/componentes/toba_componente.php`). Varios hits están dentro de `php/3ros/` y no son de nuestro alcance.
- La licencia exige conservar `licencia.txt` y los avisos de copyright. Hay 69 archivos con `Copyright`. La leyenda "desarrollado con SIU-TOBA" aparece en 1 archivo. Cualquier cambio no debe eliminar avisos.
- Tests existentes: `php/modelo/lib/testing_unitario`, `php/modelo/lib/testing_selenium`, `proyectos/toba_testing/php/testing/`, `proyectos/toba_referencia/test` y `php/testing`, `proyectos/toba_usuarios/php/testing/`, `www/js/testing` y `www/js/jsunit/tests`. Son el punto de partida de los gates; no se debilitan.

## 1. Partición en 6 áreas (ownership exclusivo)

Regla: un archivo pertenece al área de su directorio. Las excepciones listadas abajo son exhaustivas. Un manifiesto `modern/ownership.txt` (generado desde el árbol, un archivo por línea, con área) es entregable de la fase 0. Ningún agente toca un archivo fuera de su área. Si necesita un cambio ajeno, pide un cambio de contrato en `modern/CONTRACTS-PENDING.md`.

### Área 1: Núcleo y runtime
- Dueño de: `php/nucleo/*.php` (solicitudes, `toba.php`, `toba_nucleo.php`, `toba_configuracion.php`), `php/nucleo/componentes/` excepto `persistencia/`, `php/nucleo/menu/`, `php/toba_autoload.php`, `php/lib/puntos_montaje/`, `php/lib/registro/`, `php/lib/toba_config.php`, `php/lib/toba_parametros.php`, `php/lib/toba_varios.php`, `php/lib/toba_asercion.php`.
- Excepciones: `php/nucleo/toba_solicitud_servicio_rest.php` y `toba_solicitud_servicio_web.php` pertenecen al Área 6.

### Área 2: Persistencia y metadatos
- Dueño de: `php/modelo/` completo (metamodelo, `ddl/`, `estructura_db/`, `migraciones/`, `migraciones_instancia/`, `metadatos/`, `aplicacion/`, `info/`, `personalizacion/`), `php/nucleo/componentes/persistencia/`, `php/lib/db/`, `php/lib/reflexion/`, `php/lib/toba_sql.php`, `php/lib/toba_cache_db.php`, `php/lib/toba_xml_tablas.php`.
- Excepciones: `php/modelo/toba_modelo_rest.php`, `toba_modelo_servicio_web.php`, `toba_modelo_soap.php`, `toba_modelo_mocks_rest.php` pertenecen al Área 6.

### Área 3: Seguridad y sesiones
- Dueño de: `php/nucleo/lib/` (todo lo de sesiones, HTTP, criptografía, firma, hash, planificador, validación), salvo `salidas/` e `interface/`; `php/lib/toba_encriptador.php`, `php/lib/toba_validaciones.php`, `php/lib/toba_cache_db.php` NO (es del Área 2).
- Incluye: `toba_manejador_sesiones.php`, `toba_http.php`, `toba_hash.php`, `toba_firma_digital.php`, `toba_planificador_tareas.php`.
- Modificaciones de cookies de sesión (HttpOnly, SameSite), CSRF (`symfony/security-csrf` ya presente) y reglas de autorización se diseñan aquí.

### Área 4: CLI, extensiones y tooling
- Dueño de: `bin/`, `php/consola/`, `php/convenciones/`, `php/instalacion/`, `php/contrib/`, `src/SIUToba/`, `php/lib/toba_svn.php`, `php/lib/toba_extractor_clases.php`, `php/lib/toba_sincronizador_archivos.php`, `php/lib/toba_manejador_archivos.php`, `php/lib/toba_editor_archivos.php`, `php/lib/toba_ini.php`, `php/lib/toba_xml.php`, `php/lib/toba_fecha.php`, `php/lib/toba_texto.php`, `php/lib/toba_parseo.php`, `php/lib/toba_encriptador.php` NO (es del Área 3).
- Incluye el contrato de la CLI `bin/toba` y los metadatos de extensión Arai.

### Área 5: UI y assets
- Dueño de: `www/` (css, js, skins, img, firmador_pdf), `php/nucleo/tipo_pagina/`, `php/nucleo/lib/salidas/`, `php/nucleo/lib/interface/`, `php/nucleo/componentes/` solo en la parte de renderizado de UI si se separa por manifiesto, `exportaciones/`, `proyectos/toba_editor/`, `proyectos/toba_usuarios/` (UI).
- `www/js/jsunit/` y `www/js/testing/` no se modifican (ver NO TOCAR).

### Área 6: REST y compatibilidad
- Dueño de: `php/nucleo/toba_solicitud_servicio_rest.php`, `php/nucleo/toba_solicitud_servicio_web.php`, `php/modelo/toba_modelo_rest.php`, `php/modelo/toba_modelo_servicio_web.php`, `php/modelo/toba_modelo_soap.php`, `php/modelo/toba_modelo_mocks_rest.php`, `www/swagger/`, y la capa de compatibilidad de rutas `/rest/v1` y `/rest/v2` (dependencia `siu-toba/rest`).
- `proyectos/toba_referencia/` es fixture compartido. Sólo el Área 6 modifica sus servicios; el resto lo lee.

### Ownership transversal (no es área de código)
- `modern/` (plan, manifiesto, harness diferencial, reportes): owner orquestador. No se mezcla con el código del fork.
- `proyectos/toba_testing/`: pertenece al área cuyo código prueba. Sólo se agregan casos, nunca se borran ni se relajan aserciones.
- `CHANGELOG.md`, `MODIFICACIONES.md` (nuevo): sólo append, owner orquestador.
- `composer.json`, `composer.lock`, `VERSION`, `docker-compose.yml`, `.gitlab-ci.yml`, `licencia.txt`: owner orquestador. Cambios sólo con decisión registrada.

## 2. Modernizaciones seguras por área

Principio general: cada cambio es comportamiento-neutro salvo que se declare y pruebe lo contrario. Una modernización se acepta sólo si el diferencial (sección 4) da cero diferencias no normalizadas.

### Restricción transversal: versión de PHP (decisión D1)
- Mientras D1 no esté resuelta, el código no usa sintaxis de PHP 8.2+ (readonly classes, tipos `true`/DNF, constantes de clase tipadas, `#[\Override]`). Aplica a todas las áreas.
- Se permiten enums, propiedades `readonly`, `match`, named arguments y tipos unión (PHP 8.1 y superiores), pero sólo si la verificación de D1 confirma que el baseline 8.1 no se rompe.

### Área 1 (núcleo/runtime)
- Agregar tipos de retorno y de parámetros nativos en clases hoja (solo tras auditoría de llamadores con `rg`), empezando por tipos ya declarados en PHPDoc.
- Eliminar código muerto solo con prueba de no-referencia: búsqueda por nombre de clase, por string (metadatos guardados en BD, plantillas, configuraciones) y por reflexión.
- Introducir un contenedor de DI interno y mínimo para código nuevo (`modern/` namespace). Las clases legacy mantienen `toba::instancia()` y singletons.
- Normalizar el autoload hacia PSR-4 sólo para el namespace nuevo. `toba_autoload.php` sigue siendo el cargador del código legacy.

### Área 2 (persistencia/metadatos)
- Tipar las firmas de acceso a datos sin cambiar nombres de métodos ni de columnas. Mantener SQL idéntico byte a byte donde ya existe; cualquier cambio de SQL es una migración con prueba de equivalencia de resultados.
- Consultas preparadas donde hoy hay concatenación, con prueba diferencial de resultados. Sin cambios de esquema en esta fase.
- Sin cambios en las migraciones existentes; las nuevas siguen el formato actual.

### Área 3 (seguridad/sesiones)
- Sustituir `md5(` en contextos de seguridad (no de identificadores de compatibilidad) por SHA-256 o HMAC. Documentar cada hash que deba mantenerse por compatibilidad de datos guardados.
- Reemplazar `unserialize(` sobre datos no confiables por JSON o por formato explícito, manteniendo lectura del formato viejo con migración de datos registrada.
- Auditar `eval(` y eliminarlo cuando exista alternativa equivalente probada.
- Cookies de sesión: HttpOnly, Secure en HTTPS, SameSite=Lax o Strict. Como la compatibilidad de clientes es requisito, la configuración queda parametrizable con el valor anterior como perfil de compatibilidad.
- CSRF: validar tokens en todas las acciones que cambian estado; el token se genera con `random_bytes`.
- Sin cambios en la lógica de permisos de la BD; sólo se endurece la verificación en el servidor.

### Área 4 (CLI/extensiones)
- Declarar `strict_types=1` solo en archivos nuevos de CLI y de tooling, o en archivos hoja de `php/lib/` con auditoría de llamadores (`toba_fecha`, `toba_texto`). En el resto no, porque cambia coerción y puede romper contratos.
- Tipar opciones de comandos y salidas en código nuevo; la CLI conserva nombres de comandos, flags, códigos de salida y formato de salida.
- Modernizar `php/convenciones/` a PHP_CodeSniffer actual sin alterar las reglas de estilo existentes.

### Área 5 (UI/assets)
- Ninguna modernización de lógica. Sólo: escapado de salida con `laminas-escaper` (ya en composer) donde se detecte salida sin escapar, con prueba visual y de HTML.
- UI nueva opcional y adaptadores, detrás de un flag, responsive y accesible (WCAG 2.2 AA). No reemplaza skins ni personalizaciones existentes.
- Assets: no se minifican ni se reemplazan bibliotecas de `www/js/` en esta fase.

### Área 6 (REST y compatibilidad)
- Fijar el contrato de `/rest/v1` y `/rest/v2` con fixtures del baseline antes de tocar código.
- Tipado de DTOs y serialización sólo con salida idéntica (status, headers, cuerpo normalizado).
- Documentar el OpenAPI de `www/swagger/` y validarlo contra el fork y el baseline.

## 3. Lo que NO se toca, y por qué

| Elemento | Motivo |
|---|---|
| `php/3ros/**` | Copias de terceros. Se actualizan sólo vía composer/upstream, nunca a mano. |
| Nombres de clases, métodos y funciones públicas legacy | ABI pública. Guaraní y los proyectos de consumidores las usan. |
| Firmas de métodos públicos | Cambiarlas rompe subclases de consumidores. Sólo se agregan parámetros opcionales al final, con prueba. |
| Rutas y URLs (`/rest/v1`, `/rest/v2`, `index.php?...`, `www/`) | Clientes externos. |
| Hooks y eventos de `toba_nucleo` / Arai | Extensiones de proyectos existentes. |
| CLI `bin/toba`: nombres de comandos, flags, códigos de salida | Scripts de despliegue de consumidores. |
| Metadatos `apex_*` y su formato | Se guardan en la BD de cada instancia. Cambiarlos exige migración de cada instancia. |
| SQL de instalación y migraciones existentes (`migraciones/`) | Son históricas; un cambio rompe instancias existentes. |
| Formato y lectura de sesiones existentes | Sesiones activas se invalidarían de golpe. |
| `composer.lock` salvo actualización deliberada | Reproducibilidad. |
| `licencia.txt`, copyright y leyenda "desarrollado con SIU-TOBA" | Obligación de licencia. |
| `www/js/jsunit/`, `www/js/testing/`, bibliotecas JS de `www/js/` | Terceros. |
| `proyectos/toba_referencia/` como fixture | Lo usan todos los diferenciales; cambiarlo invalida la comparación. |
| Esquema de la BD de la plataforma (postgres:18) | Fuera de alcance de esta fase. |

Decisiones abiertas:
- D1: PHP mínimo. El fork declara `>=8.3`. SPEC 4.1 dice que Guaraní 3.23 corre Toba 3.4.x sobre PHP 8.1. Hay que confirmar con la documentación oficial de Guaraní y con su `composer.lock`. Hasta entonces, el fork mantiene la restricción de la sección 2 (sin sintaxis 8.2+). Si Guaraní exige 8.1, la capa de compatibilidad se prueba en la imagen 8.1, no sólo en 8.3.
- D2: motor de BD de los diferenciales. `docker-compose.yml` fija `postgres:18`. Hay que confirmar que el baseline v3.5.2 soporta PostgreSQL 18 o documentar la versión usada en el baseline.

## 4. Diseño de la batería diferencial (baseline v3.5.2 vs fork)

### 4.1 Principio
Mismo código de prueba, misma imagen, mismos datos y mismo orden de ejecución; sólo cambia el árbol de código. Baseline y fork corren en contenedores idénticos, con imagen fijada por digest.

### 4.2 Entornos
- Baseline: `git worktree add` (solo lectura) del tag `v3.5.2` en un directorio fuera del repo del fork, por ejemplo `/run/media/linsaftw/SDD/work/toba-baseline/`. Sin push, sin force.
- Fork: el árbol de `modernization/base` en su estado actual.
- Imagen PHP: `php:8.3-cli` (o la imagen `siudocker/php:8.3-web-v1.6.0`) fijada por digest; mismos extensiones (`ext-curl`, `ext-mbstring`).
- Composer: imagen `composer:2` fijada por tag y digest; `composer install` desde el `composer.lock` de cada lado. Si el baseline tiene su propio lock, se usa ese.
- Base de datos: `postgres:18` (o la versión confirmada en D2), dos instancias separadas, una por lado, con el mismo dump inicial.
- Sin datos reales: fixtures sintéticos. Sin red hacia sistemas SIU de producción. Las pruebas de red se limitan a `localhost`.

### 4.3 Inputs

1. HTTP del runtime web: lista fija de solicitudes contra `proyectos/toba_referencia` y `toba_editor`, con sesión inicial, login con credenciales ficticias, y los casos de error (401, 403, 404, 500, CSRF inválido, sesión expirada).
2. REST: colección de requests a `/rest/v1` y `/rest/v2` generada desde `www/swagger/` y desde fixtures oficiales autorizados.
3. CLI: lista fija de comandos `bin/toba` con argumentos y entradas por stdin.
4. Unit / harness: `php/modelo/lib/testing_unitario`, `proyectos/toba_testing/php/testing`, `proyectos/toba_referencia/php/testing`.
5. Persistencia: secuencias de operaciones de metadatos (crear, editar, borrar, instalar, migrar) sobre una instancia limpia.
6. Sesiones: secuencias de login, uso, expiración y logout, con cookies.

### 4.4 Outputs y estado a comparar

| Capa | Qué se captura | Cómo |
|---|---|---|
| HTTP | status, headers (orden y nombres), cuerpo | hash del cuerpo normalizado |
| REST | status, headers, JSON canónico | serialización con claves ordenadas |
| CLI | código de salida, stdout, stderr | texto normalizado |
| Unit | pass/fail/error por caso, mensajes | reporte del runner |
| BD | esquema (`pg_dump --schema-only`), filas de tablas `apex_*` y de datos, ordenadas por PK | dump canónico |
| Sesiones | contenido de la tabla de sesiones, cookies emitidas | campos no deterministas excluidos |
| Logs de la aplicación | eventos y niveles | categorías y orden, sin timestamps |
| Eventos / hooks | lista de hooks disparados y su orden | traza de ejecución |

### 4.5 Normalización (sólo no determinismo documentado)
- Timestamps: se reemplazan por un marcador. Se usa reloj fijo (`faketime` o `TOBA_NOW` si existe) para comparación exacta.
- Tokens CSRF, IDs de sesión, `random_bytes`: se reemplazan por marcadores de la misma longitud. Se registra cada reemplazo.
- Orden de filas sin `ORDER BY`: se ordena por PK antes de comparar.
- IDs autoincrementales: se comparan por mapeo de aparición, no por valor absoluto, y se reportan.
- Cualquier otra normalización debe estar listada en `modern/diff/NORMALIZATION.md` con motivo. Sin lista, no se acepta.

### 4.6 Criterios
- Diferencial de HTTP, REST, CLI, BD y eventos: cero diferencias no normalizadas. Cada diferencia se registra como defecto o como decisión explícita con motivo.
- Unit: mismo conjunto de casos pasa en ambos lados. Ningún caso nuevo debilita un caso existente.
- Cada modernización indica qué capa del diferencial la cubre. Un cambio sin cobertura diferencial no se integra.

### 4.7 Benchmarks equivalentes
- Mismo dataset, misma imagen, mismo hardware, mismo warmup y duración.
- Medir: latencia p50/p95/p99 de las solicitudes de la sección 4.3 y tiempo de la CLI. Con `k6` o script local según SPEC 7.
- Reportar la diferencia por componente, no una cifra absoluta.

### 4.8 Herramientas y ejecución
- Scripts en `modern/diff/` (bash y PHP). Se ejecutan en Docker, no en el host.
- Salida en `modern/diff/out/<fecha>/` con baseline y fork lado a lado y un reporte `REPORT.md`.
- El diferencial se corre en cada integración de área y antes de cualquier declaración de "recodificado".

## 5. Fases propuestas

0. Inventario automático: símbolos PHP, clases, herencia, funciones, hooks, rutas web, endpoints, esquemas SQL y fixtures. Genera `modern/ownership.txt`. Sin cambios en código.
1. Baseline reproducible: imagen fijada, worktree del tag v3.5.2, suite actual pasa en el baseline. Se registra lo que no pasa en el baseline (no es nuestro defecto, pero se documenta).
2. Harness diferencial sobre el baseline contra sí mismo: debe dar cero diferencias. Si da diferencias, el harness tiene no determinismo sin normalizar.
3. Diferencial fork contra baseline sin cambios: debe dar cero diferencias. Es la línea base del fork.
4. Modernizaciones por área, en orden de riesgo: Área 4 (CLI/tooling), Área 3 (seguridad, con prueba de sesiones), Área 1, Área 2, Área 6, Área 5.
5. Revisión de compatibilidad con Guaraní (D1) y de licencia (MODIFICACIONES.md, avisos).

## 6. Lo que este plan no afirma
- No se ejecutó PHP, Docker, composer ni tests. PHP no está instalado en el host. El inventario y las cifras de este plan salen de `grep`/`find` sobre el árbol, no de ejecución.
- Los hits de `md5(`, `unserialize(` y `eval(` son conteos por búsqueda de texto. No indican explotabilidad; cada uno requiere revisión.
- El conteo de 60 archivos con `namespace` y de 69 con `Copyright` es aproximado (búsqueda de texto).
