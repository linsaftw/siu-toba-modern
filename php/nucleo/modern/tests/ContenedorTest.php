<?php
/**
 * Pruebas del contenedor de DI de Toba\Modern (sin PHPUnit, sin base de datos).
 * Ejecucion: php php/nucleo/modern/tests/ContenedorTest.php  (sale con 1 si falla algo)
 */
require_once __DIR__ . '/../cargador.php';
\Toba\Modern\Cargador::registrar();

use Toba\Modern\DI\Contenedor;
use Toba\Modern\DI\ErrorContenedor;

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

function lanza(callable $f, string $clase): bool
{
	try {
		$f();
	} catch (\Throwable $e) {
		return $e instanceof $clase;
	}
	return false;
}

$c = new Contenedor();
$c->vincular('nuevo', fn() => new \stdClass());
afirmar($c->obtener('nuevo') !== $c->obtener('nuevo'), 'vincular: cada obtener crea una instancia nueva');

$c->compartir('unico', fn() => new \stdClass());
afirmar($c->obtener('unico') === $c->obtener('unico'), 'compartir: la misma instancia en llamadas sucesivas');

$contador = 0;
$c->compartir('contado', function () use (&$contador) { $contador++; return $contador; });
$c->obtener('contado');
$c->obtener('contado');
afirmar($contador === 1, 'compartir: la factoria se invoca una sola vez');

$c->vincular('dep', fn(Contenedor $ct) => $ct->obtener('base') . '-dep');
$c->vincular('base', fn() => 'base');
afirmar($c->obtener('dep') === 'base-dep', 'resolucion de dependencias anidadas');

afirmar($c->tiene('base') && !$c->tiene('inexistente'), 'tiene() distingue registrados y no registrados');

afirmar(lanza(fn() => $c->obtener('inexistente'), ErrorContenedor::class), 'identificador desconocido lanza ErrorContenedor');

$c->vincular('a', fn(Contenedor $ct) => $ct->obtener('b'));
$c->vincular('b', fn(Contenedor $ct) => $ct->obtener('a'));
afirmar(lanza(fn() => $c->obtener('a'), ErrorContenedor::class), 'ciclo de dependencias lanza ErrorContenedor');

$intentos = 0;
$c->vincular('falla', function () use (&$intentos) {
	$intentos++;
	if ($intentos === 1) {
		throw new \RuntimeException('fallo controlado');
	}
	return 'ok';
});
$primera = lanza(fn() => $c->obtener('falla'), \RuntimeException::class);
afirmar($primera && $c->obtener('falla') === 'ok', 'una factoria que falla no deja el ciclo marcado');

$c->compartir('pendiente', fn() => 'v1');
$c->obtener('pendiente');
$c->compartir('pendiente', fn() => 'v2');
afirmar($c->obtener('pendiente') === 'v2', 'volver a registrar un compartido descarta la instancia previa');

afirmar(lanza(fn() => $c->vincular('', fn() => 1), ErrorContenedor::class), 'identificador vacio es rechazado');

echo "\n$total pruebas, $fallos fallos\n";
exit($fallos === 0 ? 0 : 1);
