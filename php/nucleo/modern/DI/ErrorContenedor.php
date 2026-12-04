<?php
declare(strict_types=1);
namespace Toba\Modern\DI;

/**
 * Error lanzado por el contenedor de inyeccion de dependencias interno
 * (identificador desconocido, ciclo de dependencias o factoria invalida).
 * @package Toba\Modern\DI
 */
class ErrorContenedor extends \RuntimeException
{
}
