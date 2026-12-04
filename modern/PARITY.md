# Paridad verificada: SIU-Toba baseline vs candidato

Fecha: 2026-12-03. Baseline: `6219e6127` (v3.5.2 + compat) y v3.4.3 (`e7efa797e`, con parche de compat sin commit). Candidato: `modernization/integration` = `191fb6547`.

## 1. Suite upstream (`modern/scripts/baseline.sh`, categorias y `todas`)

Fuente: lineas `Test cases run: X/Y, Passes, Failures, Exceptions` de `.artifacts/<tag>/07-<cat>.log`.

| Categoria | v3.4.3 (pasados / fallados / excepciones) | Candidato (pasados / fallados / excepciones) | Veredicto |
|---|---|---|---|
| varios | 51 / 3 / 8 | 51 / 3 / 8 | igual |
| objetos | 28 / 0 / 159 | 28 / 0 / 64 | mejor (menos excepciones) |
| items | 6 / 0 / 8 | 6 / 0 / 8 | igual |
| administrador | 15 / 0 / 25 | 15 / 0 / 25 | igual |
| ef | 0 / 0 / 19 | 0 / 0 / 19 | igual |
| todas (22 casos) | 97 / 4 / 218 | 97 / 4 / 123 | sin empeorar |

Lectura: pasados y fallados son identicos en todas las categorias. Excepciones bajan de 218 a 123. La diferencia en `objetos` (159 frente a 64) no esta explicada; el candidato coincide con el baseline 3.5.2 (64), asi que no es deriva del candidato. Es la diferencia entre ramas del baseline, no una mejora de producto demostrada.

Caveat: `todas` no es gate. `toba test automaticos` sale con 0 aunque haya fallos. Las 4 fallas y 123 excepciones son preexistentes (ver `modern/VERIFY-REAL-REGRESSIONS.md`).

Lint: 9 archivos con error de sintaxis en `php/3ros/` en ambos lados (mismo conteo).

## 2. Diferencial de superficie (`modern/diff/run.sh`, corrida 20261203T230002)

208 artefactos (CLI 33, DB 8, HTTP 155, unit 12): 208 iguales, 0 distintos.

## 3. Porcentaje verificado sobre `modern/inventory/symbols.json`

Superficie declarada en `symbols.json` (campo `counts`):

| Simbolo | Cantidad |
|---|---|
| clases + interfaces + traits + enums + anonimas | 5630 + 231 + 84 + 8 + 15 = 5968 |
| funciones de archivo | 407 |
| constantes (const + define) | 101 + 699 = 800 |
| metodos (publicos + protegidos + privados) | 28975 + 3299 + 2978 = 35252 |
| endpoints web PHP | 13 |
| comandos CLI | 11 |
| tablas apex_* referenciadas | 577 |
| proyectos + entry points bin | 5 + 13 = 18 |

Total: 5968 + 407 + 800 + 35252 + 13 + 11 + 577 + 18 = **43046**.

Verificado por ejecucion identica en ambos lados (`diff` 208/208):
- Comandos CLI: 11 de 11 (solo `--help`, exit 0 en ambos).
- Endpoints web: 13 de 13 (estado, cabeceras y cuerpo normalizados iguales; sin POST con formularios reales).

Total verificado: 24 / 43046 = **0.056%**.

Clases, funciones, metodos y tablas apex: 0 verificados por paridad directa. La suite cubre parte del codigo pero tiene 123 excepciones en ambos lados, asi que no cuenta como paridad por simbolo.

Advertencia: el denominador incluye `vendor/` (3017 archivos PHP). Un porcentaje sobre el framework solo (`php/`, `proyectos/`, `www/`, `bin/`, `src/`) requiere un recorte por area que aun no se hizo.

### 3.1 Denominador separado por area (2026-12-04, desde `symbols.json.counts` y `coverage.php_by_area`)

Las cifras por area salen de `coverage.php_by_area` (clases+interfaces+traits+enums+anonimas, funciones y metodos; suman exactamente los totales de la tabla de arriba).

| Area | Clases y tipos | Funciones | Metodos | Total |
|---|---|---|---|---|
| framework (`php/`, `proyectos/`, `www/`, `bin/`, `src/`) | 2899 | 146 | 14750 | 17795 |
| vendor (`vendor/`, 3rd party) | 3069 | 250 | 20502 | 23821 |
| modern (`modern/`) | 0 | 11 | 0 | 11 |
| sin area (constantes 800, tablas apex 577, endpoints web 13, comandos CLI 11, proyectos+bin 18) | | | | 1419 |

Control: 17795 + 23821 + 11 + 1419 = 43046 (igual al total de la seccion 3).

Verificados (sin cambios en esta seccion; ver 3.2): endpoints web 13 y comandos CLI 11, ambos contados en la fila "sin area".
- Sobre el total 43046: 24 / 43046 = 0.056%.
- Sobre el denominador de framework mas sin area (sin vendor ni modern): 24 / 19214 = 0.12%.
- Sobre vendor: 0 verificados (0 / 23821); vendor no es objetivo de paridad y no se reporta como porcentaje de producto.
- Por simbolo en framework (clases, funciones, metodos): 0 verificados por paridad directa.

### 3.2 Diferencial CLI ampliado (2026-12-04)

- Corrida: `modern/diff/cli/run.sh` sobre el worktree `siu-toba-wt-integration` (rama `modernization/integration`, candidato con cambios sin commitear de esa sesion) contra `v3.5.2` (`git archive`). Imagen: `siu-toba-php83:local`. Bajo `.artifacts/heavy.lock`.
- Artefactos: `.artifacts/cli-20261204T021219/` del worktree de integracion.
- Casos: 47 (38 en `cases.tsv` antes de esta entrega, mas 9 nuevos). Resultado: 47 iguales, 0 distintos, exit 0 en ambos lados, 0 casos vacuos (sin "No se encuentra la carpeta de Toba").
- Divergencias intencionales: ninguna en la CLI. Las dos divergencias intencionales (404 en REST) estan en REST, no en la CLI, y no se ejecutaron en esta corrida (ver 3.3).
- Los casos cubren nombres validos de comando de primer nivel (`--help`) y entradas de nombre inexistente o inseguro. Los 11 simbolos CLI de `symbols.json` no se mapearon uno a uno: el conteo verificado de simbolos se mantiene en 11 (no se sube).

### 3.3 REST y prueba de contrato de errores (2026-12-04)

- `proyectos/toba_referencia/test/rest/ErroresContratoTest.php`: NOT_RUN. Requiere instalacion Toba creada y base de datos accesible (su cabecera lo indica). En el intento de 3.5.2 la instalacion interactiva termino por EOF (`.artifacts/3.5.2/06-install.log`), asi que no se pudo levantar la instancia en esta entrega.
- `php -l` PASS sobre `php/nucleo/lib/toba_rest.php`, `recurso_deportes.php` y `ErroresContratoTest.php` (imagen `siu-toba-php83:local`).
- Desviaciones intencionales registradas en `MODIFICACIONES.md` (seccion 2026-12-04): persona inexistente 200 a 404; ruta inexistente 500 a 404. No se cuentan como paridad identica.

## Pendiente

- Esquema, auth y personalizacion contra candidato: NOT_RUN.
- REST y `ErroresContratoTest.php` contra instalacion real: NOT_RUN (ver 3.3).
- Verificacion por simbolo: mapear tests y artefactos a simbolos de `symbols.json`.
