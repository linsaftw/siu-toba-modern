<?php
/*
 * Carga clases de php/ (toba_autoload) bajo error_reporting=E_ALL y cuenta
 * Deprecated/Warning. Uso: php deprec-load.php <dir-php> [prefijo1,prefijo2,...]
 * Solo carga clases cuyo archivo empieza por un prefijo (por defecto: todo menos 3ros/ y vendor/).
 * Salida: una linea por evento "EVT|<tipo>|<archivo>|<linea>|<mensaje>" y "LOADSUM|..." al final.
 */
error_reporting(E_ALL);
ini_set("display_errors", "0");
$dir = rtrim($argv[1] ?? '/src', '/');
$prefijos = isset($argv[2]) && $argv[2] !== '' ? explode(',', $argv[2]) : [];
$eventos = 0;
$fatales = 0;
set_error_handler(function ($no, $str, $file, $line) use (&$eventos) {
    if ($no & (E_DEPRECATED | E_USER_DEPRECATED | E_WARNING | E_USER_WARNING)) {
        $tipo = ($no & (E_DEPRECATED | E_USER_DEPRECATED)) ? 'Deprecated' : 'Warning';
        $eventos++;
        $rel = str_replace('/src/', '', (string) $file);
        echo "EVT|$tipo|$rel|$line|" . str_replace(["\n", "\r", "|"], [' ', ' ', '/'], $str) . "\n";
    }
    return true;
});
require $dir . '/toba_autoload.php';
spl_autoload_register(['toba_autoload', 'cargar']);
$ref = new ReflectionClass('toba_autoload');
$prop = $ref->getProperty('clases');
$prop->setAccessible(true);
$mapa = $prop->getValue();
$cargadas = 0;
foreach ($mapa as $clase => $rel) {
    if (strpos($rel, '3ros/') !== false || strpos($rel, 'vendor/') !== false) {
        continue;
    }
    if ($prefijos) {
        $ok = false;
        foreach ($prefijos as $p) {
            if (strpos($rel, $p) === 0) {
                $ok = true;
            }
        }
        if (!$ok) {
            continue;
        }
    }
    $cargadas++;
    try {
        class_exists($clase, true) || interface_exists($clase, true);
    } catch (Throwable $e) {
        $fatales++;
        echo "FATAL|$clase|" . str_replace(["\n", "|"], [" ", "/"], $e->getMessage()) . "\n";
    }
}
echo "LOADSUM|clases_mapeadas=" . count($mapa) . "|intentadas=$cargadas|eventos=$eventos|fatales=$fatales\n";
