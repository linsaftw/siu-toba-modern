# MODIFICACIONES

Registro de cambios sobre el framework SIU-Toba (fork de `SIU-Toba/framework`, base tag `v3.5.2`).
Este archivo deja constancia de cada modificación respecto del original, conforme a `licencia.txt`.
Los avisos de copyright y la leyenda "desarrollado con SIU-TOBA" no se modificaron.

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
