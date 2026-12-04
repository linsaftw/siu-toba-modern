<?php
/**
 * Prueba diferencial de la configuracion de la cookie de sesion (Area 3, seguridad y sesiones).
 *
 * Uso (CLI, dentro de Docker php:8.3-cli):
 *   php sesion_cookies_test.php <raiz> [--http]
 *
 * <raiz> es un directorio que contiene php/nucleo/lib/session_handlers/ (baseline v3.5.2 o fork).
 * Sin --http: comprueba que los handlers cargan y que get_options() no cambia la politica de almacenamiento.
 * Con --http: levanta un servidor embebido (php -S) con cookie_probe_router.php, que inicia una sesion real y
 * devuelve las cabeceras Set-Cookie. Se prueba HTTP y HTTPS (TLS terminado en un proxy, simulado con ?https=1).
 * La salida es JSON normalizado; run_docker.sh la compara entre baseline y fork.
 */

$raiz = $argv[1] ?? null;
$modo_http = in_array('--http', $argv, true);
if ($raiz === null || ! is_dir($raiz . '/php/nucleo/lib/session_handlers')) {
	fwrite(STDERR, "Raiz invalida: $raiz\n");
	exit(2);
}
$raiz = realpath($raiz);

if ($modo_http) {
	echo json_encode(prueba_http($raiz), JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n";
	exit(0);
}

// En CLI los seteos de sesion no se pueden aplicar (SG(headers_sent) es verdadero): se comprueban via get_options().
require_once $raiz . '/php/nucleo/lib/session_handlers/toba_session_handler.php';
require_once $raiz . '/php/nucleo/lib/session_handlers/toba_session_files_handler.php';
$resultado = array();
foreach (array('toba_session_handler', 'toba_session_files_handler') as $clase) {
	$h = new $clase();
	$h->read_env_settings();
	$opciones = $h->get_options();
	$resultado[$clase] = array(
		'session.save_handler' => $opciones['session.save_handler'] ?? null,
		'session.save_path' => $opciones['session.save_path'] ?? null,
	);
}
echo json_encode($resultado, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES) . "\n";

function prueba_http($raiz)
{
	$resultado = array();
	foreach (array('/' => 'http', '/?https=1' => 'https') as $ruta => $esquema) {
		$puerto = 18000 + random_int(0, 900);
		$router = __DIR__ . '/cookie_probe_router.php';
		$cmd = sprintf('php -S 127.0.0.1:%d %s', $puerto, escapeshellarg($router));
		// proc_open con env=null hereda el entorno tal cual (incluidas las variables vacias, que proc_open descarta si se pasan en un arreglo).
		putenv("TOBA_TEST_ROOT=$raiz");
		$proc = proc_open($cmd, array(1 => array('file', '/dev/null', 'w'), 2 => array('file', '/dev/null', 'w')), $pipes, __DIR__, null);
		if (! is_resource($proc)) {
			return array('error' => 'no se pudo iniciar php -S');
		}
		$cuerpo = false;
		$cabeceras = array();
		for ($i = 0; $i < 100 && $cuerpo === false; $i++) {
			usleep(100000);
			$ctx = stream_context_create(array('http' => array('ignore_errors' => true, 'timeout' => 5)));
			$cuerpo = @file_get_contents("http://127.0.0.1:$puerto$ruta", false, $ctx);
			$cabeceras = $http_response_header ?? array();
		}
		proc_terminate($proc);
		proc_close($proc);
		$set_cookie = array();
		foreach ($cabeceras as $linea) {
			if (stripos($linea, 'Set-Cookie:') === 0) {
				// El identificador de sesion es aleatorio: se normaliza para comparar atributos.
				$set_cookie[] = preg_replace('/^(Set-Cookie: [^=]+=)[^;]+/i', '$1<ID>', $linea);
			}
		}
		$resultado[$esquema] = array(
			'cuerpo' => $cuerpo === false ? null : json_decode($cuerpo, true),
			'set_cookie' => $set_cookie,
		);
	}
	return $resultado;
}
