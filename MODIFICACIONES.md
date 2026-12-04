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

### php/modelo/info/toba_catalogo_items_base.php — método `ordenar()`
- Cambio: si la carpeta inicial no está en el listado de items (catálogo sin raíz), `ordenar()` retorna antes de recorrer el árbol. Antes llamaba `set_nivel()` sobre `false` y terminaba en fatal (`Call to a member function set_nivel() on false`).
- Motivo: `buscar_carpeta_inicial()` devuelve `false` en ese caso y el guard no existía.
- Comportamiento observable: el caso normal (con raíz) no cambia. Sin raíz, el catálogo ya no falla y conserva el orden de carga.
- Prueba: `proyectos/toba_referencia/test/info/CatalogoItemsBaseTest.php` (`php` en Docker `php:8.3-cli` con digest fijo). Sin el guard falla con el fatal; con el guard, 8 pruebas OK.
