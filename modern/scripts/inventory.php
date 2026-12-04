<?php
/**
 * Inventario estatico de SIU-Toba (fork modern).
 *
 * Genera modern/inventory/symbols.json y modern/inventory/README.md.
 *
 * Uso (desde la raiz del repo, dentro de Docker; PHP no esta en el host):
 *   docker run --rm --user "$(id -u):$(id -g)" -v "$PWD":/src -w /src \
 *     php:8.3-cli php modern/scripts/inventory.php
 *
 * Opciones: --root=<dir> (por defecto el cwd), --out=<dir relativo a root>
 *           (por defecto modern/inventory).
 *
 * Metodo: analisis lexico con token_get_all(TOKEN_PARSE). No incluye ni ejecuta
 * codigo del framework (el bootstrap de Toba tiene efectos secundarios), por lo
 * que Reflection no se usa. Cada .php se valida con TOKEN_PARSE; si un archivo no
 * parsea o no se puede leer, el script lo reporta y sale con codigo 1.
 *
 * Limitaciones conocidas (tambien en README.md): declaraciones generadas
 * dinamicamente (eval, include de codigo generado), visibilidad de propiedades
 * con declaracion multiple por linea y modificadores de declaraciones con tipos
 * complejos se infieren por aproximacion lexica.
 */

declare(strict_types=1);

ini_set('memory_limit', '1G');

/** Tokens que se ignoran en el analisis (no son significativos). */
const INV_IGNORED_TOKENS = [T_WHITESPACE, T_COMMENT, T_DOC_COMMENT, T_OPEN_TAG, T_OPEN_TAG_WITH_ECHO, T_INLINE_HTML, T_BAD_CHARACTER];

const INV_MODIFIER_TOKENS = [
    T_PUBLIC => 'public', T_PROTECTED => 'protected', T_PRIVATE => 'private',
    T_STATIC => 'static', T_ABSTRACT => 'abstract', T_FINAL => 'final',
    T_READONLY => 'readonly', T_VAR => 'public',
];

const INV_NAME_TOKENS = [T_STRING, T_NAME_QUALIFIED, T_NAME_FULLY_QUALIFIED, T_NAME_RELATIVE];

const INV_SCOPE_KINDS = ['class', 'func'];

// ---------------------------------------------------------------------------
// Utilidades
// ---------------------------------------------------------------------------

function inv_fail(string $msg): never
{
    fwrite(STDERR, "inventory: $msg\n");
    exit(2);
}

/**
 * Lista todos los archivos bajo $root (sin descender en .git ni en directorios
 * simbolicos). Devuelve rutas relativas a $root, ordenadas.
 *
 * @return string[]
 */
function inv_list_files(string $root): array
{
    $dirIt = new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS);
    $filter = new RecursiveCallbackFilterIterator($dirIt, static function (SplFileInfo $f): bool {
        if ($f->isDir()) {
            return $f->getFilename() !== '.git' && !$f->isLink();
        }
        return true;
    });
    $files = [];
    $prefix = rtrim($root, '/') . '/';
    foreach (new RecursiveIteratorIterator($filter) as $path => $info) {
        if ($info->isFile()) {
            $files[] = substr((string) $path, strlen($prefix));
        }
    }
    sort($files, SORT_STRING);
    return $files;
}

/** Normaliza una lista de fragmentos de codigo a texto compacto. */
function inv_join(array $parts): string
{
    $s = trim(implode(' ', $parts));
    $s = preg_replace('/\s+/', ' ', $s) ?? $s;
    $s = str_replace(['( ', ' )', '[ ', ' ]', ' ;'], ['(', ')', '[', ']', ';'], $s);
    $s = preg_replace('/\s*,\s*/', ', ', $s) ?? $s;
    return trim($s);
}

/** Convierte cadenas latin1 (archivos SIU-Toba) a UTF-8 para el JSON. */
function inv_utf8(mixed $v): mixed
{
    if (is_string($v)) {
        return mb_check_encoding($v, 'UTF-8') ? $v : mb_convert_encoding($v, 'UTF-8', 'ISO-8859-1');
    }
    if (is_array($v)) {
        foreach ($v as $k => $item) {
            $v[$k] = inv_utf8($item);
        }
    }
    return $v;
}

/**
 * Tokens significativos. Lanza ParseError si el archivo no parsea.
 *
 * @return list<array{id: int|string, text: string, line: int}>
 */
function inv_tokens(string $src): array
{
    $out = [];
    foreach (token_get_all($src, TOKEN_PARSE) as $raw) {
        if (is_array($raw)) {
            [$id, $text, $line] = $raw;
            if ($id === T_CLOSE_TAG) {
                $out[] = ['id' => ';', 'text' => ';', 'line' => $line];
                continue;
            }
            if (in_array($id, INV_IGNORED_TOKENS, true)) {
                continue;
            }
            $out[] = ['id' => $id, 'text' => $text, 'line' => $line];
        } else {
            $out[] = ['id' => $raw, 'text' => $raw, 'line' => 0];
        }
    }
    return $out;
}

/** Modificadores declarados justo antes de la posicion $i (hasta ; { o }). */
function inv_mods(array $t, int $i): array
{
    $mods = [];
    for ($k = $i - 1, $steps = 0; $k >= 0 && $steps < 40; $k--, $steps++) {
        $id = $t[$k]['id'];
        if ($id === ';' || $id === '{' || $id === '}') {
            break;
        }
        if (isset(INV_MODIFIER_TOKENS[$id])) {
            $mods[] = INV_MODIFIER_TOKENS[$id];
        }
    }
    return array_values(array_unique($mods));
}

function inv_visibility(array $mods): string
{
    foreach (['private', 'protected'] as $v) {
        if (in_array($v, $mods, true)) {
            return $v;
        }
    }
    return 'public';
}

function inv_has_scope(array $frames): bool
{
    foreach ($frames as $f) {
        if (in_array($f['kind'], INV_SCOPE_KINDS, true)) {
            return true;
        }
    }
    return false;
}

/**
 * Analiza un archivo PHP. Lanza ParseError si el archivo no es PHP valido.
 *
 * @return array<string, mixed>
 */
function inv_analyze(string $rel, string $src): array
{
    $t = inv_tokens($src);
    $n = count($t);
    $at = static fn(int $k): array => $t[$k] ?? ['id' => null, 'text' => '', 'line' => 0];

    $ns = '';
    $namespaces = [];
    $imports = [];
    $classes = [];
    $functions = [];
    $constants = [];
    $frames = [];
    $pending = null;
    $depth = 0;
    $paren = 0;

    for ($i = 0; $i < $n; $i++) {
        $tk = $t[$i];
        $id = $tk['id'];
        $txt = $tk['text'];
        $prev = $at($i - 1);
        $next = $at($i + 1);
        $top = $frames ? $frames[count($frames) - 1] : null;

        // Llaves: abren/cierran frames (bloques, clases, funciones).
        if ($id === '{' || $id === T_CURLY_OPEN || $id === T_DOLLAR_OPEN_CURLY_BRACES) {
            $depth++;
            if ($pending !== null) {
                $frames[] = ['kind' => $pending['kind'], 'depth' => $depth, 'ref' => $pending['ref'] ?? null];
                $pending = null;
            } else {
                $frames[] = ['kind' => 'block', 'depth' => $depth, 'ref' => null];
            }
            continue;
        }
        if ($id === '}') {
            while ($frames && $frames[count($frames) - 1]['depth'] >= $depth) {
                array_pop($frames);
            }
            $depth--;
            continue;
        }
        if ($id === '(') {
            $paren++;
            continue;
        }
        if ($id === ')') {
            $paren--;
            continue;
        }
        if ($id === ';') {
            $pending = null;
            continue;
        }

        // namespace X;  /  namespace X { ... }   (no incluye namespace\foo)
        if ($id === T_NAMESPACE && $next['id'] !== T_NS_SEPARATOR) {
            $name = '';
            $j = $i + 1;
            while ($j < $n && $t[$j]['id'] !== ';' && $t[$j]['id'] !== '{') {
                if (in_array($t[$j]['id'], INV_NAME_TOKENS, true)) {
                    $name .= $t[$j]['text'];
                }
                $j++;
            }
            $ns = $name;
            if ($name !== '') {
                $namespaces[$name] = true;
            }
            if ($at($j)['id'] === '{') {
                $pending = ['kind' => 'block', 'ref' => null];
            }
            $i = $j - 1;
            continue;
        }

        // use: imports a nivel archivo, o uso de trait dentro de clase.
        if ($id === T_USE) {
            if ($top !== null && $top['kind'] === 'class') {
                $names = [];
                $j = $i + 1;
                while ($j < $n && $t[$j]['id'] !== ';' && $t[$j]['id'] !== '{') {
                    if (in_array($t[$j]['id'], INV_NAME_TOKENS, true)) {
                        $names[] = $t[$j]['text'];
                    }
                    $j++;
                }
                $classes[$top['ref']]['traits'] = array_merge($classes[$top['ref']]['traits'], $names);
                $i = $j - 1;
            } elseif (!inv_has_scope($frames) && $paren === 0) {
                $parts = [];
                $j = $i + 1;
                while ($j < $n && $t[$j]['id'] !== ';') {
                    $parts[] = $t[$j]['text'];
                    $j++;
                }
                $imports[] = inv_join($parts);
                $i = $j - 1;
            }
            continue;
        }

        // class / interface / trait / enum y clases anonimas.
        if (in_array($id, [T_CLASS, T_INTERFACE, T_TRAIT, T_ENUM], true) && $prev['id'] !== T_DOUBLE_COLON) {
            $kindName = match ($id) {
                T_INTERFACE => 'interface',
                T_TRAIT => 'trait',
                T_ENUM => 'enum',
                default => 'class',
            };
            $named = $next['id'] === T_STRING && $prev['id'] !== T_NEW;
            if (!$named) {
                // new class(...) extends X implements Y { ... }
                $anonName = 'class@anonymous:' . $rel . ':' . $tk['line'];
                $classes[] = [
                    'name' => $anonName, 'type' => 'anonymous_class', 'file' => $rel, 'line' => $tk['line'],
                    'modifiers' => [], 'extends' => [], 'implements' => [], 'traits' => [],
                    'methods' => [], 'constants' => [], 'properties' => [],
                ];
                $headerEnd = $i + 1;
                $ext = [];
                $impl = [];
                $mode = null;
                while ($headerEnd < $n && $t[$headerEnd]['id'] !== '{' && $t[$headerEnd]['id'] !== ';') {
                    $hid = $t[$headerEnd]['id'];
                    if ($hid === T_EXTENDS) {
                        $mode = 'extends';
                    } elseif ($hid === T_IMPLEMENTS) {
                        $mode = 'implements';
                    } elseif (in_array($hid, INV_NAME_TOKENS, true) && $mode !== null) {
                        if ($mode === 'extends') { $ext[] = $t[$headerEnd]['text']; } else { $impl[] = $t[$headerEnd]['text']; }
                    }
                    $headerEnd++;
                }
                $idx = count($classes) - 1;
                $classes[$idx]['extends'] = $ext;
                $classes[$idx]['implements'] = $impl;
                $pending = ['kind' => 'class', 'ref' => $idx];
                $i = $headerEnd - 1;
                continue;
            }

            $fqn = $ns !== '' ? $ns . '\\' . $next['text'] : $next['text'];
            $mods = [];
            foreach (inv_mods($t, $i) as $m) {
                if (in_array($m, ['abstract', 'final', 'readonly'], true)) {
                    $mods[] = $m;
                }
            }
            $ext = [];
            $impl = [];
            $mode = null;
            $j = $i + 2;
            while ($j < $n && $t[$j]['id'] !== '{' && $t[$j]['id'] !== ';') {
                $hid = $t[$j]['id'];
                if ($hid === T_EXTENDS) {
                    $mode = 'extends';
                } elseif ($hid === T_IMPLEMENTS) {
                    $mode = 'implements';
                } elseif (in_array($hid, INV_NAME_TOKENS, true) && $mode !== null) {
                    if ($mode === 'extends') { $ext[] = $t[$j]['text']; } else { $impl[] = $t[$j]['text']; }
                }
                $j++;
            }
            $classes[] = [
                'name' => $fqn, 'type' => $kindName, 'file' => $rel, 'line' => $tk['line'],
                'modifiers' => $mods, 'extends' => $ext, 'implements' => $impl, 'traits' => [],
                'methods' => [], 'constants' => [], 'properties' => [],
            ];
            $pending = ['kind' => 'class', 'ref' => count($classes) - 1];
            $i = $j - 1;
            continue;
        }

        // function: metodo (dentro de clase), funcion de archivo, o closure.
        if ($id === T_FUNCTION) {
            $j = $i + 1;
            if ($at($j)['id'] === '&') {
                $j++;
            }
            $nameTok = $at($j);
            if ($nameTok['id'] === '(' || $nameTok['id'] === null) {
                $pending = ['kind' => 'func', 'ref' => null]; // closure: solo abre scope
                continue;
            }
            $name = $nameTok['text'];
            $mods = inv_mods($t, $i);
            // Parametros: texto entre los parentesis externos.
            $inner = [];
            $pd = 0;
            $k = $j + 1;
            for (; $k < $n; $k++) {
                $x = $t[$k]['id'];
                if ($x === '(') {
                    $pd++;
                    if ($pd === 1) {
                        continue;
                    }
                } elseif ($x === ')') {
                    $pd--;
                    if ($pd === 0) {
                        break;
                    }
                }
                $inner[] = $t[$k]['text'];
            }
            $params = inv_join($inner);
            $k++;
            $ret = [];
            for (; $k < $n && $t[$k]['id'] !== '{' && $t[$k]['id'] !== ';'; $k++) {
                $ret[] = $t[$k]['text'];
            }
            $returns = ltrim(inv_join($ret), ': ');
            $method = [
                'name' => $name,
                'visibility' => inv_visibility($mods),
                'static' => in_array('static', $mods, true),
                'abstract' => in_array('abstract', $mods, true),
                'final' => in_array('final', $mods, true),
                'signature' => $name . '(' . $params . ')' . ($returns !== '' ? ': ' . $returns : ''),
                'line' => $tk['line'],
            ];
            if ($top !== null && $top['kind'] === 'class') {
                $classes[$top['ref']]['methods'][] = $method;
            } elseif (!inv_has_scope($frames)) {
                $functions[] = [
                    'name' => $ns !== '' ? $ns . '\\' . $name : $name,
                    'signature' => $method['signature'], 'file' => $rel, 'line' => $tk['line'],
                ];
            }
            $pending = ['kind' => 'func', 'ref' => null];
            $i = $k - 1;
            continue;
        }

        // const: constantes de clase o de archivo.
        if ($id === T_CONST && $paren === 0) {
            $names = [];
            $pd = 0;
            $k = $i + 1;
            for (; $k < $n && $t[$k]['id'] !== ';'; $k++) {
                if ($t[$k]['id'] === '(') {
                    $pd++;
                } elseif ($t[$k]['id'] === ')') {
                    $pd--;
                } elseif ($t[$k]['id'] === '=' && $pd === 0 && $k > 0) {
                    $names[] = $t[$k - 1]['text'];
                }
            }
            $vis = inv_visibility(inv_mods($t, $i));
            if ($top !== null && $top['kind'] === 'class') {
                foreach ($names as $cn) {
                    $classes[$top['ref']]['constants'][] = ['name' => $cn, 'visibility' => $vis, 'line' => $tk['line']];
                }
            } elseif (!inv_has_scope($frames)) {
                foreach ($names as $cn) {
                    $constants[] = [
                        'name' => $ns !== '' ? $ns . '\\' . $cn : $cn, 'kind' => 'const',
                        'file' => $rel, 'line' => $tk['line'],
                    ];
                }
            }
            continue;
        }

        // define('NAME', ...) en cualquier nivel fuera de metodos de objeto.
        if ($id === T_STRING && strtolower($txt) === 'define' && $next['id'] === '('
            && $at($i + 2)['id'] === T_CONSTANT_ENCAPSED_STRING
            && !in_array($prev['id'], [T_OBJECT_OPERATOR, T_NULLSAFE_OBJECT_OPERATOR, T_DOUBLE_COLON, T_FUNCTION], true)) {
            $lit = $at($i + 2)['text'];
            $constants[] = [
                'name' => substr($lit, 1, -1), 'kind' => 'define', 'file' => $rel, 'line' => $tk['line'],
            ];
            continue;
        }

        // Propiedades de clase: variables a nivel de clase (fuera de parametros).
        if ($id === T_VARIABLE && $paren === 0 && $top !== null && $top['kind'] === 'class') {
            $vis = inv_visibility(inv_mods($t, $i));
            $classes[$top['ref']]['properties'][] = [
                'name' => substr($txt, 1), 'visibility' => $vis,
                'static' => in_array('static', inv_mods($t, $i), true), 'line' => $tk['line'],
            ];
        }
    }

    // Declaraciones de clase: ordenar y deduplicar trait/uso.
    foreach ($classes as &$c) {
        $c['traits'] = array_values(array_unique($c['traits']));
    }
    unset($c);

    return [
        'path' => $rel,
        'tokens' => $n,
        'namespaces' => array_keys($namespaces),
        'imports' => $imports,
        'classes' => $classes,
        'functions' => $functions,
        'constants' => $constants,
    ];
}

/** Estadisticas de un archivo SQL (sentencias por tipo). */
function inv_sql_stats(string $src): array
{
    $patterns = [
        'create_table' => '/\bCREATE\s+(?:GLOBAL\s+|TEMPORARY\s+)?TABLE\b/i',
        'alter_table' => '/\bALTER\s+TABLE\b/i',
        'insert' => '/\bINSERT\s+INTO\b/i',
        'update' => '/^\s*UPDATE\s+\S/mi',
        'delete' => '/^\s*DELETE\s+FROM\b/mi',
        'create_other' => '/\bCREATE\s+(?:OR\s+REPLACE\s+)?(?:FUNCTION|PROCEDURE|VIEW|INDEX|SEQUENCE|TRIGGER|UNIQUE\s+INDEX)\b/i',
        'drop' => '/\bDROP\s+(?:TABLE|VIEW|FUNCTION|SEQUENCE|INDEX|TRIGGER)\b/i',
    ];
    $stats = [];
    foreach ($patterns as $k => $re) {
        $stats[$k] = preg_match_all($re, $src);
    }
    return $stats;
}

/** Descripcion de un comando CLI leida de get_info() (aproximacion por regex). */
function inv_cli_info(string $src): string
{
    if (preg_match('/function\s+get_info\s*\(\s*\)\s*\{\s*return\s+([\'"])(.*?)\1/s', $src, $m)) {
        return inv_utf8($m[2]);
    }
    return '';
}

// ---------------------------------------------------------------------------
// Programa principal
// ---------------------------------------------------------------------------

$opts = getopt('', ['root::', 'out::']);
$root = realpath($opts['root'] ?? getcwd()) ?: inv_fail('root no existe');
$outRel = $opts['out'] ?? 'modern/inventory';
$outDir = str_starts_with($outRel, '/') ? $outRel : $root . '/' . $outRel;
if (!is_dir($outDir) && !mkdir($outDir, 0775, true)) {
    inv_fail("no se pudo crear $outDir");
}

$allFiles = inv_list_files($root);
$phpFiles = [];
$sqlFiles = [];
$staticByExt = [];
foreach ($allFiles as $rel) {
    $ext = strtolower(pathinfo($rel, PATHINFO_EXTENSION));
    if ($ext === 'php') {
        $phpFiles[] = $rel;
    } elseif ($ext === 'sql') {
        $sqlFiles[] = $rel;
    }
    if (preg_match('#(^|/)www/#', $rel) && $ext !== 'php') {
        $staticByExt[$ext === '' ? '(sin extension)' : $ext] = ($staticByExt[$ext === '' ? '(sin extension)' : $ext] ?? 0) + 1;
    }
}
ksort($staticByExt);

$analyzed = [];
$problems = [];
$apexTables = [];
$apexRe = '/\bapex_[a-z0-9_]+/i';
$apexRefRe = '/\b(?:FROM|JOIN|INTO|UPDATE|TABLE)\s+["`]?(apex_[a-z0-9_]+)/i';

foreach ($phpFiles as $rel) {
    $src = file_get_contents($root . '/' . $rel);
    if ($src === false) {
        $problems[] = ['file' => $rel, 'error' => 'no legible'];
        continue;
    }
    try {
        $analyzed[] = inv_analyze($rel, $src);
    } catch (ParseError $e) {
        $problems[] = ['file' => $rel, 'error' => 'parse: ' . $e->getMessage() . ' (linea ' . $e->getLine() . ')'];
        continue;
    }
    if (preg_match_all($apexRefRe, $src, $m)) {
        foreach (array_unique(array_map('strtolower', $m[1])) as $tbl) {
            $apexTables[$tbl]['php_files'][] = $rel;
        }
    }
}

$sqlStats = [];
foreach ($sqlFiles as $rel) {
    $src = file_get_contents($root . '/' . $rel);
    if ($src === false) {
        $problems[] = ['file' => $rel, 'error' => 'no legible (sql)'];
        continue;
    }
    $sqlStats[] = ['path' => $rel, 'bytes' => strlen($src)] + inv_sql_stats($src);
    if (preg_match_all($apexRe, $src, $m)) {
        foreach (array_unique(array_map('strtolower', $m[0])) as $tbl) {
            $apexTables[$tbl]['sql_files'][] = $rel;
        }
    }
}
ksort($apexTables);
$apexOut = [];
foreach ($apexTables as $tbl => $refs) {
    $apexOut[$tbl] = [
        'sql_files' => array_values(array_unique($refs['sql_files'] ?? [])),
        'php_files' => array_values(array_unique($refs['php_files'] ?? [])),
    ];
}

// Entidades agregadas.
$classList = [];
$functionList = [];
$constantList = [];
$namespaces = [];
$imports = 0;
$methodVis = ['public' => 0, 'protected' => 0, 'private' => 0];
$propCount = 0;
$typeCounts = ['class' => 0, 'interface' => 0, 'trait' => 0, 'enum' => 0, 'anonymous_class' => 0];
$constKinds = ['const' => 0, 'define' => 0];
$tokenTotal = 0;
$endpoints = [];
$cli = [];

foreach ($analyzed as $a) {
    $tokenTotal += $a['tokens'];
    foreach ($a['namespaces'] as $ns) {
        $namespaces[$ns] = true;
    }
    $imports += count($a['imports']);
    foreach ($a['classes'] as $c) {
        $typeCounts[$c['type']]++;
        foreach ($c['methods'] as $m) {
            $methodVis[$m['visibility']]++;
        }
        $propCount += count($c['properties']);
        $classList[] = $c;
    }
    foreach ($a['functions'] as $f) {
        $functionList[] = $f;
    }
    foreach ($a['constants'] as $c) {
        $constKinds[$c['kind']]++;
        $constantList[] = $c;
    }
    if (preg_match('#(^|/)www/#', $a['path'])) {
        $endpoints[] = $a['path'];
    }
    if (str_starts_with($a['path'], 'php/consola/comandos/') && preg_match('#/comando_[^/]+\.php$#', $a['path'])) {
        foreach ($a['classes'] as $c) {
            if (str_starts_with($c['name'], 'comando_') && $c['name'] !== 'comando_toba') {
                $cli[] = [
                    'command' => 'toba ' . substr($c['name'], 8),
                    'class' => $c['name'],
                    'file' => $a['path'],
                    'info' => inv_cli_info((string) file_get_contents($root . '/' . $a['path'])),
                ];
            }
        }
    }
}
sort($endpoints, SORT_STRING);
usort($cli, static fn(array $x, array $y): int => strcmp($x['command'], $y['command']));

$bin = [];
foreach ($allFiles as $rel) {
    if (str_starts_with($rel, 'bin/') && substr_count($rel, '/') === 1) {
        $bin[] = $rel;
    }
}

$projects = [];
foreach (glob($root . '/proyectos/*', GLOB_ONLYDIR) ?: [] as $dir) {
    $projects[] = basename($dir);
}
sort($projects, SORT_STRING);

$analyzedCount = count($analyzed);
$totalCount = count($phpFiles);
$unanalyzed = array_column($problems, 'file');
$coverageOk = $analyzedCount === $totalCount && $problems === [];

// Desglose por area: el codigo del framework se separa de vendor/ y de modern/
// (herramientas y copias de trabajo del fork), para no mezclar conteos.
$frameworkDirs = ['php', 'proyectos', 'www', 'bin', 'src'];
$areaOf = static function (string $rel) use ($frameworkDirs): string {
    $top = explode('/', $rel, 2)[0];
    return match (true) {
        $top === 'vendor' => 'vendor',
        $top === 'modern' => 'modern',
        in_array($top, $frameworkDirs, true) => 'framework',
        default => 'other',
    };
};
$byArea = [];
foreach ($phpFiles as $rel) {
    $area = $areaOf($rel);
    $byArea[$area] ??= ['php_files' => 0, 'analyzed' => 0, 'classes' => 0, 'functions' => 0, 'methods' => 0];
    $byArea[$area]['php_files']++;
}
foreach ($analyzed as $a) {
    $area = $areaOf($a['path']);
    $byArea[$area]['analyzed']++;
    $byArea[$area]['functions'] += count($a['functions']);
    foreach ($a['classes'] as $c) {
        $byArea[$area]['classes']++;
        $byArea[$area]['methods'] += count($c['methods']);
    }
}
ksort($byArea);

$symbols = [
    'schema' => 1,
    'generator' => 'modern/scripts/inventory.php',
    'method' => 'token_get_all(TOKEN_PARSE); sin inclusion ni ejecucion de codigo del framework',
    'php_version' => PHP_VERSION,
    'coverage' => [
        'all_files_total' => count($allFiles),
        'php_files_total' => $totalCount,
        'php_files_analyzed' => $analyzedCount,
        'php_files_unanalyzed' => count($problems),
        'php_coverage_ok' => $coverageOk,
        'problems' => $problems,
        'sql_files_total' => count($sqlFiles),
        'sql_files_analyzed' => count($sqlStats),
        'php_tokens_total' => $tokenTotal,
        'php_by_area' => $byArea,
    ],
    'counts' => [
        'classes' => $typeCounts['class'],
        'interfaces' => $typeCounts['interface'],
        'traits' => $typeCounts['trait'],
        'enums' => $typeCounts['enum'],
        'anonymous_classes' => $typeCounts['anonymous_class'],
        'functions' => count($functionList),
        'constants_const' => $constKinds['const'],
        'constants_define' => $constKinds['define'],
        'methods_public' => $methodVis['public'],
        'methods_protected' => $methodVis['protected'],
        'methods_private' => $methodVis['private'],
        'properties' => $propCount,
        'namespaces' => count($namespaces),
        'imports' => $imports,
        'web_endpoints_php' => count($endpoints),
        'web_static_files' => array_sum($staticByExt),
        'apex_tables_referenced' => count($apexOut),
        'cli_commands' => count($cli),
        'projects' => count($projects),
        'bin_entry_points' => count($bin),
    ],
    'classes' => $classList,
    'functions' => $functionList,
    'constants' => $constantList,
    'web' => [
        'endpoints_php' => $endpoints,
        'static_by_extension' => $staticByExt,
    ],
    'sql' => [
        'files' => $sqlStats,
    ],
    'apex_tables' => $apexOut,
    'cli' => [
        'bin' => $bin,
        'commands' => $cli,
    ],
    'projects' => $projects,
];

$json = json_encode(inv_utf8($symbols), JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR);
file_put_contents($outDir . '/symbols.json', $json . "\n");

// README con conteos (generado; no editar a mano).
$c = $symbols['counts'];
$cov = $symbols['coverage'];
$problemLines = $problems === []
    ? '- Ninguno. Todos los archivos .php parsearon con TOKEN_PARSE.'
    : implode("\n", array_map(static fn(array $p): string => '- `' . $p['file'] . '`: ' . $p['error'], $problems));
$areaTable = '';
foreach ($byArea as $area => $s) {
    $areaTable .= sprintf("| %s | %d | %d | %d | %d | %d |\n", $area, $s['php_files'], $s['analyzed'],
        $s['classes'], $s['functions'], $s['methods']);
}
$readme = <<<MD
# Inventario estatico de SIU-Toba (fork modern)

Generado por `modern/scripts/inventory.php` (PHP {$symbols['php_version']}, dentro de Docker).
Artefacto principal: `modern/inventory/symbols.json`.

## Como regenerar

```
docker run --rm --user "\$(id -u):\$(id -g)" -v "\$PWD":/src -w /src \\
  php:8.3-cli php modern/scripts/inventory.php
```

El script sale con codigo 1 si algun `.php` no fue analizado. Opciones: `--root=<dir>`, `--out=<dir>`.

## Cobertura

| Medida | Valor |
|---|---|
| Archivos totales bajo la raiz (sin `.git`) | {$cov['all_files_total']} |
| Archivos `.php` totales | {$cov['php_files_total']} |
| Archivos `.php` analizados (TOKEN_PARSE ok) | {$cov['php_files_analyzed']} |
| Archivos `.php` no analizados | {$cov['php_files_unanalyzed']} |
| Archivos `.sql` totales / analizados | {$cov['sql_files_total']} / {$cov['sql_files_analyzed']} |
| Tokens significativos procesados | {$cov['php_tokens_total']} |

Verificacion de cobertura: `php_coverage_ok = {$cov['php_coverage_ok']}`.

Desglose de archivos `.php` por area (`framework` = `php/`, `proyectos/`, `www/`, `bin/`, `src/`;
`vendor` = dependencias Composer; `modern` = herramientas y copias de trabajo del fork):

| Area | .php | Analizados | Clases/interfaces/traits/enums | Funciones | Metodos |
|---|---|---|---|---|---|
{$areaTable}
El arbol de trabajo cambia mientras se ejecutan agentes (copias temporales, `vendor/`). Los conteos
son una foto del momento de la ejecucion; el `symbols.json` que lo acompana es la fuente exacta.

Archivos no analizados:

{$problemLines}

## Conteos de simbolos (PHP)

| Simbolo | Cantidad |
|---|---|
| Clases | {$c['classes']} |
| Interfaces | {$c['interfaces']} |
| Traits | {$c['traits']} |
| Enums | {$c['enums']} |
| Clases anonimas | {$c['anonymous_classes']} |
| Funciones de archivo (incluye guardadas con `if`) | {$c['functions']} |
| Constantes `const` (nivel archivo y clase: ver `classes[].constants`) | {$c['constants_const']} |
| Constantes `define()` | {$c['constants_define']} |
| Metodos publicos | {$c['methods_public']} |
| Metodos protegidos | {$c['methods_protected']} |
| Metodos privados | {$c['methods_private']} |
| Propiedades de clase | {$c['properties']} |
| Namespaces distintos | {$c['namespaces']} |
| Sentencias `use` a nivel archivo | {$c['imports']} |

## Recursos web, SQL, CLI y proyectos

| Recurso | Cantidad |
|---|---|
| Endpoints PHP (archivos `.php` bajo un directorio `www/`) | {$c['web_endpoints_php']} |
| Recursos estaticos bajo `www/` (no PHP) | {$c['web_static_files']} |
| Tablas `apex_*` referenciadas (en SQL o en FROM/JOIN/INTO/UPDATE/TABLE de PHP) | {$c['apex_tables_referenced']} |
| Comandos CLI `toba <cmd>` (clases `comando_*` en `php/consola/comandos/`) | {$c['cli_commands']} |
| Entry points en `bin/` | {$c['bin_entry_points']} |
| Proyectos en `proyectos/` | {$c['projects']} |

Los detalles estan en `symbols.json`: `classes`, `functions`, `constants`, `web`, `sql.files` (sentencias CREATE TABLE, ALTER, INSERT, etc. por archivo), `apex_tables`, `cli`, `projects`.

## Limitaciones

- El analisis es lexico. No se usa Reflection porque incluir el framework ejecuta su bootstrap.
- Declaraciones generadas en tiempo de ejecucion (eval, codigo generado) no aparecen.
- La visibilidad de propiedades declaradas varias por linea se toma del primer modificador.
- Los argumentos y tipos de retorno se reconstruyen desde tokens (texto normalizado, no un AST completo).
- Las firmas de `get_info()` de comandos CLI se leen con una expresion regular.
- Los archivos fuente son ISO-8859-1; las cadenas se convierten a UTF-8 en el JSON.
MD;
file_put_contents($outDir . '/README.md', $readme);

fwrite(STDOUT, sprintf(
    "php: %d/%d analizados, sql: %d/%d, clases=%d interfaces=%d traits=%d enums=%d funciones=%d constantes=%d endpoints=%d apex=%d cli=%d\n",
    $analyzedCount, $totalCount, count($sqlStats), count($sqlFiles),
    $typeCounts['class'], $typeCounts['interface'], $typeCounts['trait'], $typeCounts['enum'],
    count($functionList), count($constantList), count($endpoints), count($apexOut), count($cli)
));

if (!$coverageOk) {
    fwrite(STDERR, "inventory: cobertura incompleta, no analizados: " . implode(', ', $unanalyzed) . "\n");
    exit(1);
}
exit(0);
