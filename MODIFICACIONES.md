# MODIFICACIONES

Registro de cambios sobre el framework SIU-Toba (fork de `SIU-Toba/framework`, base tag `v3.5.2`).
Este archivo deja constancia de cada modificación respecto del original, conforme a `licencia.txt`.
Los avisos de copyright y la leyenda "desarrollado con SIU-TOBA" no se modificaron.

## Área persistencia (rama `modernization/persistencia`)

### php/nucleo/lib/salidas/toba_vista_jasperreports.php — método `set_xml()`
- Cambio: el nombre del archivo XML temporal pasa de `md5(uniqid(time()))` a `bin2hex(random_bytes(16))`. Misma longitud (32 caracteres hexadecimales).
- Motivo: `uniqid()` y `time()` son predecibles; un nombre predecible permite colisiones o enlaces simbólicos en el directorio temporal.
- Comportamiento observable: ninguno para el usuario. Solo cambia el nombre del temporal. La interfaz pública (`set_xml($xml, $xpath_data_search)`) no cambia.
- Prueba: `php -l` en Docker (`php:8.3-cli` con digest fijo).

---

# Modificaciones al framework SIU-Toba

Fork: `modernization/seguridad` (desde `modernization/base`, tag `v3.5.2`).
Licencia: ver `licencia.txt`. Los avisos de copyright y la leyenda "desarrollado con SIU-TOBA" se conservan.

Cada entrada indica el archivo, el cambio, si altera el comportamiento observable y la prueba que lo cubre.

## Area 3: seguridad y sesiones

### 1. Cookie de sesion: endurecimiento opt-in (`php/nucleo/lib/session_handlers/toba_session_handler.php`)
- Cambio: el endurecimiento (`session.cookie_httponly=1`, `session.cookie_samesite=Lax` y `session.cookie_secure=1` solo cuando la solicitud llega por HTTPS) pasa a ser opt-in.
  Se activa con la variable de entorno `TOBA_SESSION_PROFILE=hardened`.
- Comportamiento observable por defecto: ninguno. Sin `TOBA_SESSION_PROFILE`, la cabecera `Set-Cookie` es la de v3.5.2 (`TOBASESION=...; path=/`), sin `HttpOnly` ni `SameSite`. Motivo: `SameSite=Lax` impide enviar la cookie en POST cruzados, lo que rompe los retornos HTTP-POST de SAML y algunos callbacks de CAS (riesgo verificado en el analisis, pendiente de prueba con un IdP real).
- Seteos individuales (tienen prioridad sobre el perfil): `TOBA_SESSION_COOKIE_HTTPONLY`, `TOBA_SESSION_COOKIE_SAMESITE` y `TOBA_SESSION_COOKIE_SECURE`.
  Para instancias con flujos IdP que quieran cookie cross-site: `TOBA_SESSION_COOKIE_SAMESITE=None` con `TOBA_SESSION_COOKIE_SECURE=1` (requiere HTTPS).
  Para endurecer solo el marcador HttpOnly: `TOBA_SESSION_COOKIE_HTTPONLY=1`.
- Comportamiento observable con `TOBA_SESSION_PROFILE=hardened`: `TOBASESION=...; path=/; HttpOnly; SameSite=Lax` (y `secure` en HTTPS). Hay que validarlo con el IdP de la instancia antes de activarlo.
- Prueba: `php/testing/seguridad/run_docker.sh` compara baseline y fork en `php:8.3-cli` (HTTP real con `php -S`, y HTTPS simulado en el proxy). Exige: fork por defecto identico al baseline; perfil `hardened` con los atributos nuevos; seteo individual `SameSite=None` aplicado sin `HttpOnly`.

### 2. Nombres de archivos temporales no predecibles (`php/nucleo/lib/toba_firma_digital.php`)
- Cambio: los nombres de archivos y carpetas temporales de `certificado_validar_CA()`, `pdf_add_attachments()` y `pdf_get_attachments()` pasan de `md5(uniqid(time()))` a `bin2hex(random_bytes(16))`. Misma longitud (32 caracteres hexadecimales).
- Comportamiento observable: ninguno para el usuario. El nombre temporal ya no es predecible, lo que evita ataques de enlace simbolico o colision en `get_path_temp()`.
- Prueba: `php -l` en el runner. Las rutas de error y el contrato publico no cambian.

## Pendientes conocidos (no tocados en esta entrega)
- `toba_encriptador::Encrypt()` usa `rand()` con `srand()` para la clave de un XOR legado y `md5`. Es un formato de URL (`cifrar`/`descifrar`) marcado `@deprecated`. Cambiarlo rompe los enlaces existentes. Requiere la libreria `ioncube/php-openssl-cryptor` para cargar la clase.
- `toba_manejador_sesiones::unserialize()` sobre `$_SESSION` y `toba_planificador_tareas` sobre `tarea_objeto`. Cambiar el formato invalida sesiones activas y tareas guardadas.
- `toba_memoria::validar_pedido_pagina()` devuelve `true` cuando no hay token CSRF en la sesion de la operacion (comportamiento abierto). Cerrarlo puede romper flujos existentes. Requiere auditoria de llamadores.
- `session.use_strict_mode` no se fija (no se adopto en esta entrega).

---

## Área UI y assets (rama `modernization/ui`)

### php/nucleo/lib/interface/toba_ei.php — método `ei_texto()`

Motivo: corrección de markup y escape seguro del cuerpo del texto.

- `$titulo` se imprime sin cambios, como en v3.5.2. Se revirtió el escape con `htmlspecialchars` porque rompía personalizaciones que pasan HTML intencional en los títulos. Esto mantiene el comportamiento baseline. Un título que venga de datos no confiables sigue siendo responsabilidad del llamador.
- El cierre del bloque `<pre>` era `<pre>` (error de markup); ahora es `</pre>`. Cambio de comportamiento: sí, en el markup, sin efecto visual relevante en navegadores.
- `htmlspecialchars($texto, null, ...)` pasaba `null` como flags (deprecado desde PHP 8.1). Ahora pasa `ENT_QUOTES`. El `$texto` sigue escapado. Cambio observable: comillas simples y dobles en `$texto` se codifican como entidades (`&#039;`, `&quot;`), visualmente equivalente en nodos de texto.

Firma pública (`ei_texto($texto, $titulo=null)`), nombre y parámetros: sin cambios.

Verificación: `php -l` en `php:8.3-cli` (digest fijo) sobre el archivo. No hay golden de salida de `ei_texto` en esta entrega.
---

## Área persistencia (rama `modernization/persistencia`)

### php/modelo/info/toba_catalogo_items_base.php — método `ordenar()`
- Cambio: si la carpeta inicial no está en el listado de items (catálogo sin raíz), `ordenar()` retorna antes de recorrer el árbol. Antes llamaba `set_nivel()` sobre `false` y terminaba en fatal (`Call to a member function set_nivel() on false`).
- Motivo: `buscar_carpeta_inicial()` devuelve `false` en ese caso y el guard no existía.
- Comportamiento observable: el caso normal (con raíz) no cambia. Sin raíz, el catálogo ya no falla y conserva el orden de carga.
- Prueba: `proyectos/toba_referencia/test/info/CatalogoItemsBaseTest.php` (`php` en Docker `php:8.3-cli` con digest fijo). Sin el guard falla con el fatal; con el guard, 8 pruebas OK.
---

## Área rest (rama `modernization/rest`)

### php/modelo/toba_modelo_proyecto.php — carga de mocks REST
- Cambio: se quita el `require_once('toba_modelo_mocks_rest.php')` de cabecera. Las clases `mock_autenticador` y `mock_request` ya están en el mapa de `toba_autoload` y se cargan al usarse (generación de documentación).
- Motivo: el archivo de mocks declara `extends SIUToba\rest\seguridad\proveedor_autenticacion` al cargarse. Si el autoload de composer todavía no está registrado, falla con `Class "SIUToba\rest\seguridad\proveedor_autenticacion" not found` durante `instalacion instalar`.
- Comportamiento observable: ninguno para el usuario. La API pública no cambia.
- Prueba: `php ./toba instalacion instalar -d 0 ... --no-interactive` contra PostgreSQL propio en Docker (`php:8.3-cli` con digest fijo) termina con código 0. Antes del cambio, cargar el archivo sin composer falla con el error indicado; después, ya no falla por ese motivo.

### php/nucleo/lib/toba_rest.php — `get_metodos_autenticacion()`
- Cambio: `$conf->get('autenticacion', null, 'basic')` pasa a `$conf->get('autenticacion', null, 'basic', false)`.
- Motivo: `toba_ini::get()` trata el cuarto parámetro (`obligatorio`) con default `true`, por lo que el defecto `basic` nunca se aplicaba y, si `autenticacion` no está en `servidor.ini` (como en la instalación de referencia), lanzaba `toba_error`.
- Comportamiento observable: con `autenticacion` definido no cambia nada. Sin esa clave, el método usa `basic` como documenta el código.

### php/nucleo/lib/toba_http.php — `get_nombre_servidor()`
- Cambio: `htmlentities((string) $srv_name, ...)`.
- Motivo: en CLI `SERVER_NAME` no existe y `htmlentities(null)` emite `Deprecated` en PHP 8.1+.
- Comportamiento observable: ninguno en web. En CLI deja de emitirse el Deprecated.

### proyectos/toba_referencia/php/rest/personas/deportes/recurso_deportes.php y juegos_de_mesa/recurso_juegos_de_mesa.php
- Cambio: `declare(strict_types=1);`, tipo de retorno `: array` en `_get_modelos()` y `: void` en `get_list()`.
- Motivo: hojas auditadas de la API REST de referencia (ver `docs/inventory/contratos-api.md`).
- Comportamiento observable: ninguno. Las firmas públicas (`_get_modelos`, `get_list($id_persona)`) no cambian de nombre ni de parámetros.
- Prueba: `php -l` en Docker. Las pruebas de handler (`recurso_deportesTest`, `recurso_juegos_de_mesaTest`) usan PHPUnit 4 (`PHPUnit_Framework_TestCase`) y no hay PHPUnit en `vendor/`: NOT_RUN.

### proyectos/toba_referencia/test/rest/ErroresContratoTest.php — prueba de contrato de errores (nueva)
- Prueba de contrato sobre el formato de errores de la sección 5 de `contratos-api.md`, ejecutada contra la instalación real (`bin/toba instalacion instalar` previo). Script standalone con código de salida 1 si falla.
- Casos: persona inexistente y ruta inexistente deben responder 404 y no emitir HTML ni avisos PHP.
- Estado al commitear: caso "persona inexistente" devuelve 200 con lista vacía (la spec declara 404); caso "ruta inexistente" devuelve 500 desde `siu-toba/rest` v4.1.0 ("Ruta mal formada?"). Son brechas reales, la prueba queda en rojo a propósito y no se afloja.
- Estado 2026-12-04: causa raiz de ambas brechas identificada y corregida en el candidato (ver entradas de `php/nucleo/lib/toba_rest.php` y `recurso_deportes.php` abajo). Causa 1 (ruta): `ruteador::buscar_controlador()` de la libreria lanza `\Exception` generica y `procesar()` la convierte en 500. Causa 2 (persona): `recurso_deportes::get_list()` no verificaba la existencia de la persona. Ambos archivos existen en el baseline v3.5.2 (mismo codigo sin corregir), por lo que el comportamiento 200/500 es heredado y no lo introduce el candidato; la prueba `ErroresContratoTest.php` no existe en el baseline. Verificacion funcional de la prueba (`ErroresContratoTest.php`) contra instalacion real: NOT_RUN en esta entrega (requiere instalacion con base accesible); `php -l` PASS en los archivos tocados (`siu-toba-php83:local`, 2026-12-04).
- Desviacion intencional registrada: el candidato responde 404 donde el baseline v3.5.2 responde 200 (persona inexistente) o 500 (ruta inexistente). Es un cambio de producto frente a la spec, no paridad identica; cualquier comparacion de estos dos casos debe contarse como "divergencia intencional".
- Diferencial CLI (`modern/diff/cli/run.sh`, 47 casos, `siu-toba-php83:local`, corrida 20261204T021219): 47 iguales, 0 divergencias, 0 regresiones; exit 0 en ambos lados; 0 casos vacuos (sin launcher). Los 47 son de la CLI; no incluye las rutas REST de los dos casos anteriores.
---

## Área núcleo (rama `modernization/nucleo`)

Registro de cambios sobre el codigo heredado de SIU-Toba, con la licencia del proyecto
(ver `licencia.txt`). Cada entrada indica archivo, cambio y motivo.

## 2026-12-03 — Deprecaciones PHP 8.2/8.3 en php/nucleo y php/modelo

Herramienta: `modern/scripts/deprec-scan.sh` (lint `php -l` + carga de clases del mapa
`toba_autoload` + heuristica de propiedades dinamicas) ejecutada en `php:8.3-cli` fijado por digest.

Cambios (solo declaraciones de propiedad; sin cambios de logica):

- `php/nucleo/lib/salidas/toba_imagen_captcha_empty.php`: `public $display_value;` (creacion dinamica de propiedad, PHP 8.2).
- `php/nucleo/lib/salidas/toba_vista_xslfo.php`: `public $texto_pie;` (idem).
- `php/nucleo/toba_solicitud.php`: `protected $zona;` en la clase abstracta (las subclases de solicitud
  que no la declaran la creaban dinamicamente; `toba_solicitud_web` ya la declaraba protected).
- `php/nucleo/componentes/interface/toba_ei_calendario.php` (clase `calendario`): `public $eventID;` y `public $eventUrl;`.
- `php/modelo/info/toba_catalogo_items_base.php`: `public $raices_de_objeto;`.
- `php/modelo/personalizacion/recuperador/toba_recuperador.php`: `protected $proyecto;` en la clase abstracta.

Nota de visibilidad: una propiedad dinamica es siempre publica. Donde se declara `public` se conserva
la visibilidad observable. En `toba_solicitud` y `toba_recuperador` la declaracion es `protected` porque
las subclases ya la declaran protected (PHP no permite reducir visibilidad en el hijo); no hay acceso
externo a esas propiedades en php/ ni en proyectos/ (verificado con rg).

Falsos positivos de la heuristica (no tocados): `toba_logger` (`proyecto_actual`, `modo_salida`) estan
declaradas en el trait `toba_basic_logger`.
>
## 2026-12-04 — Contrato de errores REST (404) y atribucion de los cambios

Base: `v3.5.2` del fork SIU-Toba. Licencia de estos cambios: la del proyecto (`licencia.txt`). Los avisos de copyright del archivo original se conservan. No se modifica `vendor/`: la libreria `siu-toba/rest` (v4.1.0, composer.lock) se mantiene tal cual y su licencia queda en su propio paquete.

### php/nucleo/lib/toba_rest.php — `configurar_libreria_rest()`: ruteo de recurso inexistente a 404
- Cambio: se registra un ruteador (subclase anonima de `SIUToba\rest\lib\ruteador`, mediante `set_router()`) que traduce solo la excepcion de ruteo "No se encuentra el ..." a `rest_error` 404. Las demas excepciones se relanzan sin cambio.
- Motivo: la libreria lanza `\Exception` generica y `procesar()` la convierte en 500, contra la spec (contratos-api.md, seccion 5).
- Efecto en el baseline: mismo codigo sin corregir; el candidato difiere en esta ruta.

### proyectos/toba_referencia/php/rest/personas/deportes/recurso_deportes.php — `get_list()`: persona inexistente
- Cambio: si `modelo_persona::get_datos()` no encuentra la persona se responde `rest::response()->get(false)` (404) en lugar de una lista vacia con 200.
- Motivo: la documentacion del propio recurso declara `@responses 404`.

### proyectos/toba_referencia/test/rest/ErroresContratoTest.php — prueba de contrato (nueva)
- Archivo nuevo del candidato; no existe en el baseline. Sin cambios de aserciones en esta entrega.

### php/modelo/lib/testing_unitario/toba_test_lista_casos.php — metodo nuevo `get_descripcion_caso()` (aditivo)
- Cambio: se agrega el metodo estatico `get_descripcion_caso($clase)` y `get_archivos()` lo usa en lugar de `call_user_func(array($clase, 'get_descripcion'))`. Si `get_descripcion` es estatico se invoca tal cual; si no, se invoca sobre `new $clase()` (sin argumentos).
- Motivo: en PHP 8.x `call_user_func` sobre un metodo no estatico lanza `Error`. El baseline (v3.5.2) falla al listar casos de prueba cuyo `get_descripcion` no es estatico.
- Efecto: aditivo en firmas (ABI: solo se agrega `get_descripcion_caso`; ningun simbolo del baseline se quita ni cambia). Divergencia de comportamiento: la lista de casos deja de fallar en PHP 8.x para metodos no estaticos.

### php/consola/consola.php y php/consola/comandos/comando_instalacion.php — EOF de stdin y cast de `-d` (divergencia de comportamiento)
- Cambio: cuando stdin llega a EOF durante una pregunta interactiva, la consola termina con exit 1 en lugar de aceptar el valor por defecto; el valor de `-d` se castea a numerico.
- Motivo: sin TTY el baseline (v3.5.2) toma el default y sigue, lo que enmascara instalaciones incompletas en CI. Ahora falla de forma explicita.
- Efecto: ABI sin cambios. Comportamiento distinto solo sin TTY y sin `--no-interactive`; el efecto con `--no-interactive` NO esta verificado. Prueba: `modern/diff/cli/eof_stdin_test.sh`.
