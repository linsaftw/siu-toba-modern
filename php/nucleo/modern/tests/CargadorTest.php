<?php
/**
 * Pruebas del cargador PSR-4 de Toba\Modern (sin PHPUnit, sin base de datos).
 * Ejecucion: php php/nucleo/modern/tests/CargadorTest.php  (sale con 1 si falla algo)
 */
declare(strict_types=1);

require_once __DIR__ . '/../cargador.php';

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
		echo "FAIL $descripcion\n";
	}
}

// Antes de registrar, nada se carga.
afirmar(!class_exists(\Toba\Modern\DI\Contenedor::class, false), 'sin registro: la clase no esta cargada');
\Toba\Modern\Cargador::registrar();
\Toba\Modern\Cargador::registrar(); // idempotente: no debe fallar ni registrar dos veces
afirmar(class_exists(\Toba\Modern\DI\Contenedor::class), 'registrado: Toba\Modern\DI\Contenedor se autocarga');
afirmar(class_exists(\Toba\Modern\DI\ErrorContenedor::class), 'registrado: ErrorContenedor se autocarga');
afirmar(!class_exists('Toba\Modern\NoExiste', true), 'clase inexistente del namespace no fatal (is_file falso)');
afirmar(!class_exists('Otro\Namespace\Clase', true), 'clases ajenas al namespace son ignoradas por el cargador');
\Toba\Modern\Cargador::cargar('Otro\Namespace\Clase'); // no debe lanzar ni requerir archivos
afirmar(true, 'cargar() con prefijo ajeno retorna sin efectos');

$contenedor = new \Toba\Modern\DI\Contenedor();
$contenedor->compartir('x', fn() => new \stdClass());
afirmar($contenedor->obtener('x') === $contenedor->obtener('x'), 'contenedor autocargado funciona (singleton)');

echo "\n$total pruebas, $fallos fallos\n";
exit($fallos === 0 ? 0 : 1);
