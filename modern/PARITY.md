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

## Pendiente

- Esquema, auth y personalizacion contra candidato: NOT_RUN.
- Verificacion por simbolo: mapear tests y artefactos a simbolos de `symbols.json`.
