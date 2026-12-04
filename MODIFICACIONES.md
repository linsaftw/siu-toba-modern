# Modificaciones al framework SIU-Toba

Fork: `modernization/seguridad` (desde `modernization/base`, tag `v3.5.2`).
Licencia: ver `licencia.txt`. Los avisos de copyright y la leyenda "desarrollado con SIU-TOBA" se conservan.

Cada entrada indica el archivo, el cambio, si altera el comportamiento observable y la prueba que lo cubre.

## Area 3: seguridad y sesiones

### 1. Cookie de sesion endurecida (`php/nucleo/lib/session_handlers/toba_session_handler.php`)
- Cambio: por defecto la cookie de sesion se emite con `HttpOnly`, `SameSite=Lax` y `Secure` cuando la solicitud llega por HTTPS.
  Los seteos son `session.cookie_httponly`, `session.cookie_samesite` y `session.cookie_secure`.
- Comportamiento observable: si, es el hardening documentado. La cabecera `Set-Cookie` pasa de `TOBASESION=...; path=/` a `TOBASESION=...; path=/; HttpOnly; SameSite=Lax` (y `secure` en HTTPS).
- Perfil de compatibilidad: cada seteo se sobrescribe con la variable de entorno `TOBA_SESSION_COOKIE_HTTPONLY`, `TOBA_SESSION_COOKIE_SAMESITE` y `TOBA_SESSION_COOKIE_SECURE`.
  Con `TOBA_SESSION_COOKIE_HTTPONLY=0`, `TOBA_SESSION_COOKIE_SAMESITE=` (vacio) y `TOBA_SESSION_COOKIE_SECURE=0` el resultado es identico al baseline.
- Riesgo de compatibilidad: `SameSite=Lax` impide que el navegador envie la cookie de sesion en POST cruzados desde otro sitio.
  Los flujos de retorno con POST desde un IdP externo (SAML HTTP-POST, algunos callbacks de CAS) podrian perder la sesion. Si una instancia usa esos flujos, debe fijar `TOBA_SESSION_COOKIE_SAMESITE=` o `None` con `Secure`. Pendiente de verificar con un IdP real.
- Prueba: `php/testing/seguridad/run_docker.sh` compara baseline y fork en `php:8.3-cli` (HTTP real con `php -S`, y HTTPS simulado en el proxy).

### 2. Nombres de archivos temporales no predecibles (`php/nucleo/lib/toba_firma_digital.php`)
- Cambio: los nombres de archivos y carpetas temporales de `certificado_validar_CA()`, `pdf_add_attachments()` y `pdf_get_attachments()` pasan de `md5(uniqid(time()))` a `bin2hex(random_bytes(16))`. Misma longitud (32 caracteres hexadecimales).
- Comportamiento observable: ninguno para el usuario. El nombre temporal ya no es predecible, lo que evita ataques de enlace simbolico o colision en `get_path_temp()`.
- Prueba: `php -l` en el runner. Las rutas de error y el contrato publico no cambian.

## Pendientes conocidos (no tocados en esta entrega)
- `toba_encriptador::Encrypt()` usa `rand()` con `srand()` para la clave de un XOR legado y `md5`. Es un formato de URL (`cifrar`/`descifrar`) marcado `@deprecated`. Cambiarlo rompe los enlaces existentes. Requiere la libreria `ioncube/php-openssl-cryptor` para cargar la clase.
- `toba_manejador_sesiones::unserialize()` sobre `$_SESSION` y `toba_planificador_tareas` sobre `tarea_objeto`. Cambiar el formato invalida sesiones activas y tareas guardadas.
- `toba_memoria::validar_pedido_pagina()` devuelve `true` cuando no hay token CSRF en la sesion de la operacion (comportamiento abierto). Cerrarlo puede romper flujos existentes. Requiere auditoria de llamadores.
- `session.use_strict_mode` no se fija (no se adopto en esta entrega).
