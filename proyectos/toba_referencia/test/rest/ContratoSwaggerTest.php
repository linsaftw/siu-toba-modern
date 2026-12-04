<?php
/**
 * Prueba de contrato sobre las especificaciones Swagger 2.0 de la API REST Guarani v1 y v2.
 *
 * Verifica los conteos documentados en siu-modernization/docs/inventory/contratos-api.md (seccion 2):
 *   v1: 35 paths, 39 operaciones, 56 definiciones
 *   v2: 40 paths, 44 operaciones, 68 definiciones
 * y que v2 contiene todas las rutas de v1 mas las 5 nuevas documentadas.
 *
 * Uso (los JSON se pasan por argumento; no se versionan aca):
 *   php modern/tests/rest/ContratoSwaggerTest.php <guarani_v1.json> <guarani_v2.json>
 * Sale con 1 si algun contrato no se cumple.
 */

$v1Path = $argv[1] ?? '';
$v2Path = $argv[2] ?? '';
if ($v1Path === '' || $v2Path === '') {
	fwrite(STDERR, "uso: php ContratoSwaggerTest.php <guarani_v1.json> <guarani_v2.json>\n");
	exit(2);
}

const METODOS_HTTP = ['get', 'put', 'post', 'delete', 'patch', 'options', 'head'];
const NUEVAS_EN_V2 = [
	'GET /alumnos-cambios-calidades',
	'GET /alumnos-no-regulares',
	'GET /alumnos-pasivos',
	'GET /licencias-estudiantiles',
	'POST /reaperturas-convocatorias',
];

$fallos = 0;
$total = 0;

function afirmar(bool $condicion, string $descripcion): void
{
	global $fallos, $total;
	$total++;
	if ($condicion) {
		echo "ok   $descripcion\n";
	} else {
		$fallos++;
		echo "FALLA $descripcion\n";
	}
}

/** @return array{paths:int, operaciones:int, definiciones:int, rutas:string[]} */
function resumir(string $archivo): array
{
	$json = json_decode((string) file_get_contents($archivo), true, 512, JSON_THROW_ON_ERROR);
	$rutas = [];
	$operaciones = 0;
	foreach (($json['paths'] ?? []) as $ruta => $metodos) {
		foreach ($metodos as $metodo => $_) {
			if (in_array(strtolower($metodo), METODOS_HTTP, true)) {
				$operaciones++;
				$rutas[] = strtoupper($metodo) . ' ' . $ruta;
			}
		}
	}
	return [
		'paths' => count($json['paths'] ?? []),
		'operaciones' => $operaciones,
		'definiciones' => count($json['definitions'] ?? []),
		'rutas' => $rutas,
	];
}

$v1 = resumir($v1Path);
$v2 = resumir($v2Path);

afirmar($v1['paths'] === 35, "v1 paths = 35 (real {$v1['paths']})");
afirmar($v1['operaciones'] === 39, "v1 operaciones = 39 (real {$v1['operaciones']})");
afirmar($v1['definiciones'] === 56, "v1 definiciones = 56 (real {$v1['definiciones']})");
afirmar($v2['paths'] === 40, "v2 paths = 40 (real {$v2['paths']})");
afirmar($v2['operaciones'] === 44, "v2 operaciones = 44 (real {$v2['operaciones']})");
afirmar($v2['definiciones'] === 68, "v2 definiciones = 68 (real {$v2['definiciones']})");

$faltantes = array_diff($v1['rutas'], $v2['rutas']);
afirmar($faltantes === [], 'v2 contiene todas las operaciones de v1' . ($faltantes ? ' (faltan: ' . implode(', ', $faltantes) . ')' : ''));

$nuevas = array_values(array_diff($v2['rutas'], $v1['rutas']));
sort($nuevas);
$esperadas = NUEVAS_EN_V2;
sort($esperadas);
afirmar($nuevas === $esperadas, 'las operaciones exclusivas de v2 son exactamente las 5 documentadas');

echo "\n$total pruebas, $fallos fallos\n";
exit($fallos === 0 ? 0 : 1);
