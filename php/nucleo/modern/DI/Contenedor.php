<?php
declare(strict_types=1);
namespace Toba\Modern\DI;

/**
 * Contenedor minimo de inyeccion de dependencias para codigo nuevo del nucleo.
 *
 * Convive con las clases legacy: no reemplaza toba::instancia() ni los singletons
 * existentes. Solo lo usa el codigo nuevo bajo el namespace Toba\Modern.
 *
 * - vincular(): registra una factoria (callable) bajo un identificador.
 * - compartir(): igual que vincular, pero la factoria se invoca una sola vez (singleton).
 * - obtener(): resuelve el identificador; lanza ErrorContenedor si no existe o hay ciclo.
 *
 * @package Toba\Modern\DI
 */
class Contenedor
{
	/** @var array<string, callable> */
	private array $factorias = [];
	/** @var array<string, bool> */
	private array $compartidos = [];
	/** @var array<string, mixed> */
	private array $instancias = [];
	/** @var array<string, bool> */
	private array $resolviendo = [];

	public function vincular(string $id, callable $factoria): void
	{
		$this->registrar($id, $factoria, false);
	}

	public function compartir(string $id, callable $factoria): void
	{
		$this->registrar($id, $factoria, true);
	}

	public function tiene(string $id): bool
	{
		return isset($this->factorias[$id]);
	}

	/**
	 * @return mixed
	 */
	public function obtener(string $id)
	{
		if (!$this->tiene($id)) {
			throw new ErrorContenedor("Identificador no registrado en el contenedor: '$id'");
		}
		if (array_key_exists($id, $this->instancias)) {
			return $this->instancias[$id];
		}
		if (isset($this->resolviendo[$id])) {
			throw new ErrorContenedor("Ciclo de dependencias detectado al resolver '$id'");
		}
		$this->resolviendo[$id] = true;
		try {
			$instancia = ($this->factorias[$id])($this);
		} finally {
			unset($this->resolviendo[$id]);
		}
		if ($this->compartidos[$id]) {
			$this->instancias[$id] = $instancia;
		}
		return $instancia;
	}

	private function registrar(string $id, callable $factoria, bool $compartido): void
	{
		if ($id === '') {
			throw new ErrorContenedor('El identificador no puede ser vacio');
		}
		$this->factorias[$id] = $factoria;
		$this->compartidos[$id] = $compartido;
		unset($this->instancias[$id]);
	}
}
