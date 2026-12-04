# Inventario estatico de SIU-Toba (fork modern)

Generado por `modern/scripts/inventory.php` (PHP 8.3.37, dentro de Docker).
Artefacto principal: `modern/inventory/symbols.json`.

## Como regenerar

```
docker run --rm --user "$(id -u):$(id -g)" -v "$PWD":/src -w /src \
  php:8.3-cli php modern/scripts/inventory.php
```

El script sale con codigo 1 si algun `.php` no fue analizado. Opciones: `--root=<dir>`, `--out=<dir>`.

## Cobertura

| Medida | Valor |
|---|---|
| Archivos totales bajo la raiz (sin `.git`) | 12165 |
| Archivos `.php` totales | 5237 |
| Archivos `.php` analizados (TOKEN_PARSE ok) | 5237 |
| Archivos `.php` no analizados | 0 |
| Archivos `.sql` totales / analizados | 1506 / 1506 |
| Tokens significativos procesados | 4674284 |

Verificacion de cobertura: `php_coverage_ok = 1`.

Desglose de archivos `.php` por area (`framework` = `php/`, `proyectos/`, `www/`, `bin/`, `src/`;
`vendor` = dependencias Composer; `modern` = herramientas y copias de trabajo del fork):

| Area | .php | Analizados | Clases/interfaces/traits/enums | Funciones | Metodos |
|---|---|---|---|---|---|
| framework | 2219 | 2219 | 2899 | 146 | 14750 |
| modern | 1 | 1 | 0 | 11 | 0 |
| vendor | 3017 | 3017 | 3069 | 250 | 20502 |

El arbol de trabajo cambia mientras se ejecutan agentes (copias temporales, `vendor/`). Los conteos
son una foto del momento de la ejecucion; el `symbols.json` que lo acompana es la fuente exacta.

Archivos no analizados:

- Ninguno. Todos los archivos .php parsearon con TOKEN_PARSE.

## Conteos de simbolos (PHP)

| Simbolo | Cantidad |
|---|---|
| Clases | 5630 |
| Interfaces | 231 |
| Traits | 84 |
| Enums | 8 |
| Clases anonimas | 15 |
| Funciones de archivo (incluye guardadas con `if`) | 407 |
| Constantes `const` (nivel archivo y clase: ver `classes[].constants`) | 101 |
| Constantes `define()` | 699 |
| Metodos publicos | 28975 |
| Metodos protegidos | 3299 |
| Metodos privados | 2978 |
| Propiedades de clase | 8281 |
| Namespaces distintos | 362 |
| Sentencias `use` a nivel archivo | 6172 |

## Recursos web, SQL, CLI y proyectos

| Recurso | Cantidad |
|---|---|
| Endpoints PHP (archivos `.php` bajo un directorio `www/`) | 13 |
| Recursos estaticos bajo `www/` (no PHP) | 4147 |
| Tablas `apex_*` referenciadas (en SQL o en FROM/JOIN/INTO/UPDATE/TABLE de PHP) | 577 |
| Comandos CLI `toba <cmd>` (clases `comando_*` en `php/consola/comandos/`) | 11 |
| Entry points en `bin/` | 13 |
| Proyectos en `proyectos/` | 5 |

Los detalles estan en `symbols.json`: `classes`, `functions`, `constants`, `web`, `sql.files` (sentencias CREATE TABLE, ALTER, INSERT, etc. por archivo), `apex_tables`, `cli`, `projects`.

## Limitaciones

- El analisis es lexico. No se usa Reflection porque incluir el framework ejecuta su bootstrap.
- Declaraciones generadas en tiempo de ejecucion (eval, codigo generado) no aparecen.
- La visibilidad de propiedades declaradas varias por linea se toma del primer modificador.
- Los argumentos y tipos de retorno se reconstruyen desde tokens (texto normalizado, no un AST completo).
- Las firmas de `get_info()` de comandos CLI se leen con una expresion regular.
- Los archivos fuente son ISO-8859-1; las cadenas se convierten a UTF-8 en el JSON.