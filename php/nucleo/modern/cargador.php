<?php
declare(strict_types=1);
namespace Toba\Modern;

/**
 * Cargador PSR-4 para el namespace Toba\Modern (codigo nuevo del nucleo).
 *
 * No se registra automaticamente: el codigo que lo necesite lo invoca
 * explicitamente. Asi el arranque legacy no cambia.
 * Ejemplo: require_once __DIR__.'/cargador.php'; \Toba\Modern\Cargador::registrar();
 */
final class Cargador
{
	private const PREFIJO = 'Toba\\Modern\\';

	public static function registrar(): void
	{
		static $registrado = false;
		if ($registrado) {
			return;
		}
		$registrado = true;
		spl_autoload_register([self::class, 'cargar']);
	}

	public static function cargar(string $clase): void
	{
		$prefijo = self::PREFIJO;
		if (strncmp($clase, $prefijo, strlen($prefijo)) !== 0) {
			return;
		}
		$relativa = str_replace('\\', DIRECTORY_SEPARATOR, substr($clase, strlen($prefijo)));
		$archivo = __DIR__ . DIRECTORY_SEPARATOR . $relativa . '.php';
		if (is_file($archivo)) {
			require_once $archivo;
		}
	}
}
