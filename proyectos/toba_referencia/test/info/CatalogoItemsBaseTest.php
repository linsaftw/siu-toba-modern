<?php
/**
 * Prueba de toba_catalogo_items_base::ordenar() con y sin carpeta raiz.
 *
 * Caso de regresion: si la carpeta inicial no esta en el listado de items (catalogo sin raiz),
 * buscar_carpeta_inicial() devuelve false y ordenar() llamaba set_nivel() sobre false
 * (fatal "Call to a member function set_nivel() on bool").
 *
 * Uso (sin dependencias, solo PHP):
 *   php proyectos/toba_referencia/test/info/CatalogoItemsBaseTest.php
 * Sale con 1 si algun contrato no se cumple.
 */

require_once __DIR__ . '/../../../../php/modelo/info/toba_catalogo_items_base.php';

class item_stub_catalogo
{
	public $id;
	public $id_padre;
	public $carpeta;
	public $padre = null;
	public $hijos = array();
	public $nivel = null;
	public $camino = array();

	function __construct($id, $id_padre, $carpeta = false)
	{
		$this->id = $id;
		$this->id_padre = $id_padre;
		$this->carpeta = $carpeta;
	}

	function get_id() { return $this->id; }
	function get_id_padre() { return $this->id_padre; }
	function es_carpeta() { return $this->carpeta; }
	function get_hijos() { return $this->hijos; }
	function set_padre($padre) { $this->padre = $padre; }
	function agregar_hijo($hijo) { $this->hijos[] = $hijo; }
	function set_sin_hijos() { $this->hijos = array(); }
	function set_camino($camino) { $this->camino = $camino; }
	function set_nivel($nivel) { $this->nivel = $nivel; }
	function get_nivel_prof() { return $this->nivel; }
}

class catalogo_stub extends toba_catalogo_items_base
{
	function __construct($items, $carpeta_inicial)
	{
		parent::__construct(null);
		$this->items = array();
		foreach ($items as $item) {
			$this->items[$item->get_id()] = $item;
		}
		$this->carpeta_inicial = $carpeta_inicial;
	}

	function ordenar_publico()
	{
		$this->ordenar();
	}

	function ids_ordenados()
	{
		return array_values(array_map(function ($i) { return $i->get_id(); }, $this->items));
	}
}

$fallos = 0;
$total = 0;

function afirmar_catalogo($condicion, $descripcion)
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

//--- Caso 1: catalogo sin raiz (carpeta inicial ausente) no debe romper
$sin_raiz = array(
	new item_stub_catalogo('a', 'x', true),
	new item_stub_catalogo('b', 'a', false),
);
$catalogo = new catalogo_stub($sin_raiz, 'no_existe');
try {
	$catalogo->ordenar_publico();
	afirmar_catalogo(true, 'ordenar() sin carpeta raiz no lanza error');
} catch (Throwable $e) {
	afirmar_catalogo(false, 'ordenar() sin carpeta raiz no lanza error (' . $e->getMessage() . ')');
}
afirmar_catalogo($catalogo->cantidad_items() === 2, 'sin raiz: se conservan los items');
afirmar_catalogo(
	$catalogo->ids_ordenados() === array('a', 'b'),
	'sin raiz: el orden de carga no se altera'
);

//--- Caso 2: caso normal con raiz no cambia
$raiz = new item_stub_catalogo('raiz', null, true);
$carpeta = new item_stub_catalogo('c1', 'raiz', true);
$hoja = new item_stub_catalogo('h1', 'c1', false);
$hoja_raiz = new item_stub_catalogo('h0', 'raiz', false);
$normal = new catalogo_stub(array($hoja, $carpeta, $raiz, $hoja_raiz), 'raiz');
$normal->ordenar_publico();
afirmar_catalogo($raiz->nivel === 0, 'con raiz: la carpeta raiz queda en nivel 0');
afirmar_catalogo($carpeta->nivel === 1, 'con raiz: la subcarpeta queda en nivel 1');
afirmar_catalogo($hoja->nivel === 2, 'con raiz: la hoja anidada queda en nivel 2');
afirmar_catalogo($hoja_raiz->nivel === 1, 'con raiz: la hoja directa queda en nivel 1');
afirmar_catalogo(
	$normal->ids_ordenados() === array('raiz', 'c1', 'h1', 'h0'),
	'con raiz: orden en profundidad (raiz, c1, h1, h0)'
);

echo "\n$total pruebas, $fallos fallas\n";
exit($fallos > 0 ? 1 : 0);
