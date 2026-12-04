<?php
/*
 * Heuristica estatica para "Creation of dynamic property" (PHP 8.2+):
 * por cada clase de los archivos dados, busca asignaciones $this->prop = ... y
 * reporta las propiedades no declaradas en la clase (ni heredadas dentro del mismo archivo).
 * Uso: php deprec-dynprop.php <dir-php> [prefijos,...]   (salida: DYN|archivo|clase|prop|linea)
 * Limite: no ve herencia entre archivos ni __get/__set (esas clases se marcan PARENT_EXTERNO).
 */
$dir = rtrim($argv[1], '/');
$prefijos = isset($argv[2]) && $argv[2] !== '' ? explode(',', $argv[2]) : [''];
$total = 0;
$it = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($dir, FilesystemIterator::SKIP_DOTS));
foreach ($it as $file) {
    $rel = substr($file->getPathname(), strlen($dir) + 1);
    if (!str_ends_with($rel, '.php') || str_starts_with($rel, '3ros/') || str_contains($rel, '/vendor/')) {
        continue;
    }
    $ok = false;
    foreach ($prefijos as $p) {
        if ($p === '' || str_starts_with($rel, $p)) {
            $ok = true;
        }
    }
    if (!$ok) {
        continue;
    }
    $tokens = token_get_all(file_get_contents($file->getPathname()));
    $n = count($tokens);
    $clase = null;
    $declaradas = [];
    $padre_externo = [];
    $usos = [];
    $depth = 0;
    $clase_depth = null;
    for ($i = 0; $i < $n; $i++) {
        $t = $tokens[$i];
        if (is_array($t)) {
            if ($t[0] === T_CLASS || $t[0] === T_TRAIT) {
                // nombre de clase: siguiente T_STRING
                for ($j = $i + 1; $j < $n; $j++) {
                    if (is_array($tokens[$j]) && $tokens[$j][0] === T_STRING) {
                        $clase = $tokens[$j][1];
                        break;
                    }
                }
                $clase_depth = null;
                $declaradas[$clase] = $declaradas[$clase] ?? [];
                $padre_externo[$clase] = false;
                // hereda externa? buscar 'extends' antes de '{'
                for ($k = $j + 1; $k < $n && $tokens[$k] !== '{'; $k++) {
                    if (is_array($tokens[$k]) && $tokens[$k][0] === T_EXTENDS) {
                        $padre_externo[$clase] = true;
                    }
                }
            }
            if ($clase !== null && $clase_depth === null && $t[0] === T_VARIABLE) {
                // propiedades declaradas: T_VARIABLE tras modificador public/protected/private/var/static/readonly
                $prev = null;
                for ($k = $i - 1; $k >= 0; $k--) {
                    if (is_array($tokens[$k]) && in_array($tokens[$k][0], [T_WHITESPACE, T_COMMENT, T_DOC_COMMENT], true)) {
                        continue;
                    }
                    $prev = $tokens[$k];
                    break;
                }
                if (is_array($prev) && in_array($prev[0], [T_PUBLIC, T_PROTECTED, T_PRIVATE, T_VAR, T_STATIC, T_READONLY], true)) {
                    $declaradas[$clase][ltrim($t[1], '$')] = true;
                }
            }
            if ($clase !== null && $t[0] === T_VARIABLE && $t[1] === '$this') {
                // $this -> nombre = (no ==)
                $j = $i + 1;
                while ($j < $n && is_array($tokens[$j]) && $tokens[$j][0] === T_WHITESPACE) {
                    $j++;
                }
                if (isset($tokens[$j]) && is_array($tokens[$j]) && $tokens[$j][0] === T_OBJECT_OPERATOR) {
                    $j++;
                    while ($j < $n && is_array($tokens[$j]) && $tokens[$j][0] === T_WHITESPACE) {
                        $j++;
                    }
                    if (isset($tokens[$j]) && is_array($tokens[$j]) && $tokens[$j][0] === T_STRING) {
                        $prop = $tokens[$j][1];
                        $k = $j + 1;
                        while ($k < $n && is_array($tokens[$k]) && $tokens[$k][0] === T_WHITESPACE) {
                            $k++;
                        }
                        if (isset($tokens[$k]) && $tokens[$k] === '=') {
                            $usos[] = [$clase, $prop, $t[2]];
                        }
                    }
                }
            }
        }
    }
    foreach ($usos as [$c, $prop, $linea]) {
        if (!isset($declaradas[$c][$prop]) && !$padre_externo[$c]) {
            $total++;
            echo "DYN|$rel|$c|$prop|$linea\n";
        }
    }
}
echo "DYNSUM|total=$total\n";
