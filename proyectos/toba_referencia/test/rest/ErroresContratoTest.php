<?php
/**
 * Prueba de contrato de errores de la API REST (formato de la seccion 5 de
 * siu-modernization/docs/inventory/contratos-api.md), ejecutada contra la instalacion real.
 *
 * Verifica:
 *   - un recurso inexistente responde 404 (declarado en la spec), no 200 ni 500;
 *   - el codigo esta entre los declarados en la spec (400, 403, 404, 422, 500 y exitos);
 *   - el cuerpo es tolerable: vacio, texto plano o JSON; nunca HTML;
 *   - la salida no trae Deprecated/Warning/Notice/Fatal de PHP.
 *
 * Uso (instalacion creada con bin/toba instalacion instalar y base accesible):
 *   TOBA_DIR=<raiz> TOBA_INSTANCIA=desarrollo TOBA_INSTALACION_DIR=<raiz>/instalacion \
 *     php proyectos/toba_referencia/test/rest/ErroresContratoTest.php
 * Sale con 1 si algun contrato no se cumple.
 */

$_SERVER['TOBA_PROYECTO'] = 'toba_referencia';
if (! isset($_SERVER['TOBA_INSTANCIA'])) {
	$_SERVER['TOBA_INSTANCIA'] = 'desarrollo';
}
if (! isset($_SERVER['TOBA_DIR'])) {
	$_SERVER['TOBA_DIR'] = realpath(__DIR__ . '/../../../../');
}
include $_SERVER['TOBA_DIR'] . '/proyectos/toba_referencia/test/bootstrap_test.php';

use SIUToba\rest\http\request_memoria;
use SIUToba\rest\seguridad\rest_usuario;

/** Logger sin contexto de solicitud web (en consola toba::solicitud() es null). Errores a STDERR. */
class logger_contrato_nulo implements SIUToba\rest\lib\logger
{
	public function set_nivel($nivel) {}
	public function guardar() {}
	public function desactivar() {}
	public function var_dump($variable) {}
	public function debug($mensaje) {}
	public function info($mensaje) {}
	public function notice($mensaje) {}
	public function warning($mensaje) {}
	public function crit($mensaje) { fwrite(STDERR, "[rest-crit] " . $mensaje . "\n"); }
	public function error($mensaje) { fwrite(STDERR, "[rest-error] " . $mensaje . "\n"); }
}

/** Autenticador fijo para las pruebas: siempre devuelve un usuario logueado. */
class autenticador_contrato_errores extends SIUToba\rest\seguridad\proveedor_autenticacion
{
	public function get_usuario(?SIUToba\rest\http\request $request = null)
	{
		$usuario = new rest_usuario();
		$usuario->set_usuario('user');
		return $usuario;
	}

	public function requerir_autenticacion(SIUToba\rest\http\respuesta_rest $rta) {}

	public function atiende_pedido(SIUToba\rest\http\request $request) {}
}

/** Codigos declarados en la especificacion Swagger (secciones 2 y 5 de contratos-api.md). */
const CODIGOS_DECLARADOS = [200, 201, 204, 400, 403, 404, 422, 500];

$fallos = 0;
$total = 0;

function afirmar_error($condicion, $descripcion)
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

/**
 * Ejecuta un pedido REST en memoria. Devuelve [codigo HTTP, cuerpo emitido].
 * El cuerpo es lo que procesar() escribe en la salida (es lo que recibe el cliente).
 */
function pedido_rest($metodo, $ruta)
{
	$tr = new toba_rest();
	$app = $tr->instanciar_libreria_rest();
	$tr->configurar_libreria_rest($app);
	$app->container->singleton('logger', function () { return new logger_contrato_nulo(); });
	$app->autenticador = new autenticador_contrato_errores();
	$app->request = new request_memoria($metodo, toba_rest::url_rest() . $ruta, array(), array(), array());
	ob_start();
	$app->procesar();
	$cuerpo = ob_get_clean();
	return array($app->response()->get_status(), $cuerpo);
}

function cuerpo_tolerable($cuerpo)
{
	if (trim($cuerpo) === '') {
		return true;
	}
	json_decode($cuerpo, true);
	if (json_last_error() === JSON_ERROR_NONE) {
		return true;
	}
	return stripos($cuerpo, '<html') === false;
}

function sin_avisos_php($cuerpo)
{
	return preg_match('/(Deprecated|Warning|Notice|Fatal error):/', $cuerpo) === 0;
}

//--- Caso 1: persona inexistente debe responder 404 (declarado en Swagger), no 200 con lista vacia
list($status, $cuerpo) = pedido_rest('GET', '/personas/999999999/deportes');
afirmar_error($status === 404, "persona inexistente responde 404 (recibido $status)");
afirmar_error(in_array($status, CODIGOS_DECLARADOS, true), 'persona inexistente: codigo declarado en la spec');
afirmar_error(cuerpo_tolerable($cuerpo), 'persona inexistente: cuerpo vacio, texto plano o JSON');
afirmar_error(sin_avisos_php($cuerpo), 'persona inexistente: sin Deprecated/Warning/Fatal en la salida');

//--- Caso 2: ruta inexistente debe responder 404
list($status, $cuerpo) = pedido_rest('GET', '/personas/1/ruta_que_no_existe');
afirmar_error($status === 404, "ruta inexistente responde 404 (recibido $status)");
afirmar_error(cuerpo_tolerable($cuerpo), 'ruta inexistente: cuerpo tolerable');
afirmar_error(sin_avisos_php($cuerpo), 'ruta inexistente: sin Deprecated/Warning/Fatal en la salida');

echo "\n$total pruebas, $fallos fallas\n";
exit($fallos > 0 ? 1 : 0);
