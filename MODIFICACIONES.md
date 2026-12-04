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
