<?php
ob_start(); // los handlers cierran su etiqueta PHP con salto de linea: se descarta para que las cabeceras no se envien antes de session_start
/**
 * Router de prueba para sesion_cookies_test.php --http: inicia una sesion real con el handler indicado en TOBA_TEST_ROOT.
 */
$raiz = getenv('TOBA_TEST_ROOT');
require_once $raiz . '/php/nucleo/lib/session_handlers/toba_session_handler.php';
require_once $raiz . '/php/nucleo/lib/session_handlers/toba_session_files_handler.php';
ob_end_clean();
$https = isset($_GET["https"]) && $_GET["https"] === "1";
if ($https) {
	$_SERVER["HTTPS"] = "on"; // TLS terminado en el proxy
}

$handler = new toba_session_files_handler();
$handler->read_env_settings();
$handler->configure_settings();
session_name('TOBASESION');
session_start();
$_SESSION['prueba'] = 1;
header('Content-Type: application/json');
echo json_encode(array(
	'cookie_httponly' => ini_get('session.cookie_httponly'),
	'cookie_samesite' => ini_get('session.cookie_samesite'),
	'cookie_secure' => ini_get('session.cookie_secure'),
	'save_handler' => ini_get('session.save_handler'),
));
