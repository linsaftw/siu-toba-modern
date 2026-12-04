<?php
/*
 * Prueba de generacion estable de ids html de efs de formularios Toba.
 *
 * Formula (fuente: checkout de Toba, rutas relativas a la raiz del framework):
 *  - submit del formulario: php/nucleo/componentes/interface/toba_ei.php:54 (3.5.2) / :53 (3.4.3)
 *      $this->_submit = $this->_prefijo.'_'.$this->_id[1];      ($_prefijo='form' en toba_ei_formulario.php:13)
 *  - id html del ef: php/nucleo/componentes/interface/efs/toba_ef.php:73 (3.5.2) / :72 (3.4.3)
 *      $this->id_form_orig = "ef_" . $this->padre->get_id_form() . $this->id;
 *  - multiplexado ML: toba_ef.php:547 (3.5.2) / :546 (3.4.3)
 *      $this->id_form = ($agregado !== '') ? $agregado . '_' . $this->id_form_orig : $this->id_form_orig;
 *  - POST: toba_ef.php:695 (3.5.2) / :694 (3.4.3) lee $_POST[$this->id_form]
 *
 * Solo PHP puro, sin arrancar Toba. Comprueba la formula contra el fixture sintetico
 * y detecta deriva: las lineas fuente deben seguir conteniendo la formula (TOBA_ROOT).
 * Salida: una linea por check; exit 0 solo si todos pasan.
 */
declare(strict_types=1);

const FIXTURE = __DIR__ . '/fixture/metadata-synthetic.json';

function formula_submit(string $prefijo, string $objeto): string
{
    return $prefijo . '_' . $objeto;
}

function formula_ef_orig(string $submit, string $identificador): string
{
    return 'ef_' . $submit . $identificador;
}

function formula_ef_fila(string $agregado, string $idOrig): string
{
    return $agregado !== '' ? $agregado . '_' . $idOrig : $idOrig;
}

/** @return array<string,string> identificador => id html, en el orden del arreglo recibido */
function ids_de_formulario(array $form): array
{
    $submit = formula_submit($form['prefijo'], (string) $form['objeto']);
    $ids = [];
    foreach ($form['efs'] as $ef) {
        $ids[(string) $ef['identificador']] = formula_ef_orig($submit, (string) $ef['identificador']);
    }
    ksort($ids, SORT_STRING);
    return $ids;
}

/** @return list<string> ids que aparecen mas de una vez entre todos los formularios de una pagina */
function colisiones_en_pagina(array $formularios): array
{
    $vistos = [];
    foreach ($formularios as $form) {
        foreach (ids_de_formulario($form) as $id) {
            $vistos[$id] = ($vistos[$id] ?? 0) + 1;
        }
    }
    return array_keys(array_filter($vistos, fn ($n) => $n > 1));
}

$fallos = 0;
$total = 0;
function check(string $nombre, bool $ok, string $detalle = ''): void
{
    global $fallos, $total;
    $total++;
    if (!$ok) {
        $fallos++;
    }
    echo ($ok ? 'ok - ' : 'not ok - ') . $nombre . ($detalle !== '' ? " ({$detalle})" : '') . "\n";
}

$fx = json_decode((string) file_get_contents(FIXTURE), true, 512, JSON_THROW_ON_ERROR);
$esperado = $fx['esperado'];

// 1. Golden: ids y submit exactos para cada formulario del fixture.
foreach ($fx['formularios'] as $form) {
    $obj = (string) $form['objeto'];
    $exp = $esperado[$obj];
    $exp_ef = $exp['ef'];
    ksort($exp_ef, SORT_STRING);
    check("submit {$obj}", formula_submit($form['prefijo'], $obj) === $exp['submit'], $exp['submit']);
    check("ids ef objeto {$obj}", ids_de_formulario($form) === $exp_ef);
}

// 2. Estabilidad frente al orden de filas (objeto_ei_formulario_fila no entra en la formula).
foreach ($fx['formularios'] as $form) {
    $inv = $form;
    $inv['efs'] = array_reverse($form['efs']);
    check("orden invertido no cambia ids objeto {$form['objeto']}", ids_de_formulario($inv) === ids_de_formulario($form));
}

// 3. Estabilidad frente a personalizacion: mismas claves (identificador), filas y orden distintos.
foreach ($fx['variantes_personalizacion'] as $obj => $var) {
    $base = null;
    foreach ($fx['formularios'] as $form) {
        if ((string) $form['objeto'] === (string) $obj) {
            $base = $form;
        }
    }
    check("personalizacion mantiene ids objeto {$obj}", $base !== null && ids_de_formulario(array_merge($base, ['efs' => $var['efs']])) === ids_de_formulario($base));
}

// 4. Unicidad dentro de la pagina con los formularios del fixture.
check('ids unicos en la pagina sintetica', colisiones_en_pagina($fx['formularios']) === []);

// 5. Sensibilidad: renombrar un identificador cambia el id html (ruptura a documentar, no silenciar).
$renombrado = $fx['formularios'][0];
$renombrado['efs'][0]['identificador'] = 'usuario_nuevo';
check('renombrar identificador cambia id html', ids_de_formulario($renombrado)['usuario_nuevo'] === 'ef_form_940001usuario_nuevo');

// 6. ML: prefijo de fila = agregado + '_' + id original; agregado vacio no prefija.
$f0 = $fx['formularios'][0];
$base_ids = ids_de_formulario($f0);
$ml_ok = true;
foreach ($fx['ml_agregados'] as $agr) {
    foreach ($base_ids as $id) {
        if (formula_ef_fila($agr, $id) !== $agr . '_' . $id) {
            $ml_ok = false;
        }
    }
}
check('multiplexado ML prefija con agregado', $ml_ok, implode(',', $fx['ml_agregados']));
check('agregado vacio no prefija', formula_ef_fila('', 'ef_form_940001usuario') === 'ef_form_940001usuario');

// 7. Ambiguedad documentada: la formula no separa objeto de identificador.
// objeto 94000 + "1usuario" y objeto 940001 + "usuario" producen el mismo id.
$col = colisiones_en_pagina($fx['pagina_colision']);
check('detector de colision reporta la ambiguedad objeto+identificador', $col === ['ef_form_940001usuario'], implode(',', $col));

// 8. Deriva: las lineas fuente siguen teniendo la formula (en cada checkout de Toba indicado).
$toba = getenv('TOBA_ROOT') ?: '/toba';
$label = getenv('TOBA_LABEL') ?: $toba;
$needles = [
    ['php/nucleo/componentes/interface/toba_ei.php', "\$this->_submit = \$this->_prefijo.'_'.\$this->_id[1];"],
    ['php/nucleo/componentes/interface/efs/toba_ef.php', '$this->id_form_orig = "ef_" . $this->padre->get_id_form() . $this->id;'],
    ['php/nucleo/componentes/interface/efs/toba_ef.php', "\$agregado . '_' . \$this->id_form_orig"],
    ['php/nucleo/componentes/interface/efs/toba_ef.php', 'if (isset($_POST[$this->id_form])){'],
];
foreach ($needles as [$rel, $needle]) {
    $path = $toba . '/' . $rel;
    $lineas = is_file($path) ? explode("\n", (string) file_get_contents($path)) : [];
    $hit = 0;
    foreach ($lineas as $i => $linea) {
        if (str_contains($linea, $needle)) {
            $hit = $i + 1;
            break;
        }
    }
    check("fuente {$label} {$rel}", $hit > 0, $hit > 0 ? "linea {$hit}" : 'formula no encontrada');
}

echo "{$total} checks, {$fallos} fallos\n";
exit($fallos === 0 ? 0 : 1);
