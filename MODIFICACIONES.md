# MODIFICACIONES

Registro de cambios sobre el framework SIU-Toba (fork de `SIU-Toba/framework`, base tag `v3.5.2`).
Este archivo deja constancia de cada modificación respecto del original, conforme a `licencia.txt`.
Los avisos de copyright y la leyenda "desarrollado con SIU-TOBA" no se modificaron.

## Área UI y assets (rama `modernization/ui`)

### php/nucleo/lib/interface/toba_ei.php — método `ei_texto()`

Motivo: corrección de markup y escape seguro del cuerpo del texto.

- `$titulo` se imprime sin cambios, como en v3.5.2. Se revirtió el escape con `htmlspecialchars` porque rompía personalizaciones que pasan HTML intencional en los títulos. Esto mantiene el comportamiento baseline. Un título que venga de datos no confiables sigue siendo responsabilidad del llamador.
- El cierre del bloque `<pre>` era `<pre>` (error de markup); ahora es `</pre>`. Cambio de comportamiento: sí, en el markup, sin efecto visual relevante en navegadores.
- `htmlspecialchars($texto, null, ...)` pasaba `null` como flags (deprecado desde PHP 8.1). Ahora pasa `ENT_QUOTES`. El `$texto` sigue escapado. Cambio observable: comillas simples y dobles en `$texto` se codifican como entidades (`&#039;`, `&quot;`), visualmente equivalente en nodos de texto.

Firma pública (`ei_texto($texto, $titulo=null)`), nombre y parámetros: sin cambios.

Verificación: `php -l` en `php:8.3-cli` (digest fijo) sobre el archivo. No hay golden de salida de `ei_texto` en esta entrega.
