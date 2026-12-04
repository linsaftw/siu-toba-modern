# Normalizacion del diferencial

Unica pasada: `modern/diff/normalize.sh` (sed). Se aplica a todos los artefactos capturados (cabeceras, cuerpos, salidas CLI/unit, volcados de BD). Los originales quedan en `out/<stamp>/sides/<lado>/raw/`.

Cualquier normalizacion nueva debe agregarse aqui con su motivo. Sin entrada aqui, no se acepta.

| Regla | Patron | Reemplazo | Motivo (no determinismo documentado) |
|---|---|---|---|
| Host y puerto del servidor de prueba | `localhost:<PUERTO>` o `127.0.0.1:<PUERTO>` | `<HOST>` | El puerto host se elige por ejecucion; no es comportamiento de la aplicacion. |
| Fecha de cabecera | `^Date: ...` | `Date: <DATE>` | Reloj de pared. |
| Ultima modificacion | `^Last-Modified: ...` | `Last-Modified: <LM>` | Reloj de pared: la pagina dinamica de toba emite la hora de la peticion. Se encontro al regenerar el diferencial con integration en HEAD (191fb6547) y base acb20a865: e01/e04-e09 `post.headers` diferian solo en esta cabecera. Solo se normaliza el valor; la presencia y el orden de la cabecera se comparan. |
| Longitud de cuerpo | `^Content-Length: N` | `Content-Length: <LEN>` | Depende de tokens de longitud variable ya normalizados; el cuerpo se compara igual. |
| Valor de cookie | `^Set-Cookie: NOMBRE=valor` | `Set-Cookie: NOMBRE=<COOKIE>` | Valor aleatorio de sesion. Nombre, `Path`, `HttpOnly`, `SameSite`, `Secure` y orden se comparan tal cual. |
| Id de sesion PHP | `PHPSESSID=[A-Za-z0-9,-]+` | `PHPSESSID=<SID>` | Generado al azar por PHP. |
| Marcas de tiempo | `YYYY-MM-DD[ T]HH:MM:SS(.frac)?` | `<TS>` | Reloj de pared (logs, pg_dump header, filas con timestamps). |
| Tiempo de tests | `TIEMPO: N segundos` | `TIEMPO: <N> segundos` | Duracion medida. |
| Tokens hexadecimales largos | `[a-f0-9]{32,64}` (palabra completa) | `<HEX>` | Tokens CSRF, `random_bytes`, hashes de sesion. Efecto colateral: oculta diferencias entre dos valores hex de 32 a 64 caracteres; se acepta porque el contenido de otras partes se compara igual. |
| Token de accion (`ah`) | `st<hex>.<digitos>` (p. ej. `st6b1212a310e891.94744801`) | `<AH>` | Identificador de accion de toba generado con `uniqid()` (tiempo en microsegundos mas aleatorio). Se encontro en el primer diferencial de base contra base: aparece en `action` de formularios y enlaces. |
| Token CSRF `cstoken` | `<hex 1-64>.<base64url 20+>.<base64url 20+>` | `<CSTOKEN>` | Token CSRF de toba: prefijo hex variable (1 a 16 caracteres observados) mas dos segmentos aleatorios. Se encontro en el primer diferencial de base contra base. |
| Clave de `pg_dump` 18 | `\restrict <clave>` / `\unrestrict <clave>` | `\restrict <KEY>` | `pg_dump` de PostgreSQL 18 emite una clave aleatoria por volcado para proteger el script. Se encontro en el primer diferencial de base contra base. |

## Lo que NO se normaliza

- Codigos de estado HTTP, orden y nombres de cabeceras, valores de cabeceras distintos de los anteriores, cuerpos HTML/JSON, codigos de salida de CLI, stdout/stderr de CLI, resultados de unit, esquema SQL (`pg_dump --schema-only`) y filas de tablas `apex_*` ordenadas por su texto completo (`ORDER BY 1` sobre `row_to_json`).
- IDs autoincrementales: no se mapean; ambos lados se ejecutan sobre una base recien creada con la misma secuencia, por lo que deben coincidir literalmente. Si aparecen diferencias de ID, se reportan como diferencia real.
- Rutas absolutas: ambos lados corren en `/app` dentro del contenedor, asi que no hace falta normalizarlas.
