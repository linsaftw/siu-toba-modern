# Diferencial SIU-Toba (stamp 20261203T230002)

# Diferencial: base vs integ

Artefactos comparados: 208. Iguales: 208. Distintos: 0. Solo en un lado: 0.

## Por capa

| capa | artefactos | iguales | distintos |
|---|---|---|---|
| cli | 33 | 33 | 0 |
| db | 8 | 8 | 0 |
| http | 155 | 155 | 0 |
| unit | 12 | 12 | 0 |

## HTTP (estado de la primera linea)

| peticion | base | integ | igual |
|---|---|---|---|
| e01.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e01.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e01.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e02.bad |  |  | si |
| e02.get |  |  | si |
| e02.post |  |  | si |
| e03.bad | HTTP/1.1 500 Internal Server Error | HTTP/1.1 500 Internal Server Error | si |
| e03.get | HTTP/1.1 500 Internal Server Error | HTTP/1.1 500 Internal Server Error | si |
| e03.post | HTTP/1.1 500 Internal Server Error | HTTP/1.1 500 Internal Server Error | si |
| e04.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e04.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e04.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e05.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e05.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e05.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e06.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e06.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e06.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e07.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e07.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e07.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e08.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e08.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e08.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e09.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e09.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e09.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e10.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e10.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e10.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e11.bad | HTTP/1.1 500 Internal Server Error | HTTP/1.1 500 Internal Server Error | si |
| e11.get | HTTP/1.1 500 Internal Server Error | HTTP/1.1 500 Internal Server Error | si |
| e11.post | HTTP/1.1 500 Internal Server Error | HTTP/1.1 500 Internal Server Error | si |
| e12.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e12.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e12.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e13.bad | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e13.get | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| e13.post | HTTP/1.1 200 OK | HTTP/1.1 200 OK | si |
| raiz.404 | HTTP/1.1 404 Not Found | HTTP/1.1 404 Not Found | si |
| raiz.get | HTTP/1.1 404 Not Found | HTTP/1.1 404 Not Found | si |

## CLI (codigo de salida)

| comando | base | integ | igual |
|---|---|---|---|
| c01 | 0 | 0 | si |
| c02 | 0 | 0 | si |
| c03 | 0 | 0 | si |
| c04 | 0 | 0 | si |
| c05 | 0 | 0 | si |
| c06 | 0 | 0 | si |
| c07 | 0 | 0 | si |
| c08 | 0 | 0 | si |
| c09 | 0 | 0 | si |
| c10 | 0 | 0 | si |
| c11 | 0 | 0 | si |

## Unit (codigo de salida y resumen)

- test_administrador: exit 1 vs 1; igual. Resumen izq: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 ` der: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 `
- test_ef: exit 1 vs 1; igual. Resumen izq: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 ` der: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 `
- test_items: exit 1 vs 1; igual. Resumen izq: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 ` der: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 `
- test_objetos: exit 1 vs 1; igual. Resumen izq: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 ` der: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 `
- test_varios: exit 1 vs 1; igual. Resumen izq: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 ` der: `OK Test cases run: 0/0, Passes: 0, Failures: 0, Exceptions: 0 `
- todas: exit 1 vs 1; igual. Resumen izq: `` der: ``

## Artefactos distintos (primeras 60 lineas de diff por archivo)


---

