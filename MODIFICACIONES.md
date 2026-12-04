# MODIFICACIONES

Registro de cambios sobre el framework SIU-Toba (fork de `SIU-Toba/framework`, base tag `v3.5.2`).
Este archivo deja constancia de cada modificación respecto del original, conforme a `licencia.txt`.
Los avisos de copyright y la leyenda "desarrollado con SIU-TOBA" no se modificaron.

## Área UI y assets (rama `modernization/ui`)

### php/nucleo/lib/interface/toba_ei.php — método `ei_texto()`

Motivo: hardening de salida HTML (XSS reflejado) y corrección de markup.

- `$titulo` se imprime ahora con `htmlspecialchars(..., ENT_QUOTES, 'ISO-8859-1')`. Antes se emitía sin escapar.
- El cierre del bloque `<pre>` era `<pre>` (error de markup); ahora es `</pre>`.
- `htmlspecialchars($texto, null, ...)` pasaba `null` como flags (deprecado desde PHP 8.1). Ahora pasa `ENT_QUOTES`.

Cambio de comportamiento observable (hardening documentado):
- Un `$titulo` que contenga HTML intencional (p. ej. `<i>`) se muestra como texto literal, no como markup.
- Comillas simples y dobles en `$texto` y `$titulo` se codifican como entidades. Visualmente equivalente en nodos de texto.
- Textos planos sin caracteres especiales: salida idéntica salvo el cierre `</pre>`.

Firma pública (`ei_texto($texto, $titulo=null)`), nombre y parámetros: sin cambios.

Verificación: golden diferencial baseline vs fork ejecutado con `php:8.3-cli` (ver informe de la rama).
