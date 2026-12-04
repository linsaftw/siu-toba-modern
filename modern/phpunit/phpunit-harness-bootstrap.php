<?php
// Bootstrap del HARNESS (no del producto ni de los tests). Se pasa con --bootstrap a PHPUnit,
// que reemplaza el bootstrap="bootstrap_test.php" de php-unit.xml.
//
// 1) Carga el bootstrap de consola del proyecto toba_referencia (tal cual el suite lo trae).
// 2) Simula el contexto de una solicitud REST: el mismo paso que toba_nucleo::acceso_rest()
//    hace en produccion (toba_nucleo.php, acceso_rest: solicitud = new toba_solicitud_servicio_rest()).
//    Sin eso toba::solicitud() es null y toba_logger_ws::__construct() revienta (toba_logger_ws.php:43).
//
// Igual para baseline y candidato: el archivo se copia en la imagen y no depende del lado.

$_SERVER['REQUEST_METHOD'] = 'GET';
$_SERVER['REQUEST_URI'] = '/rest/personas';
$_SERVER['HTTP_HOST'] = 'localhost';
$_SERVER['SERVER_NAME'] = 'localhost';
$_SERVER['REMOTE_ADDR'] = '127.0.0.1';

require_once $_SERVER['TOBA_DIR'] . '/proyectos/toba_referencia/test/bootstrap_test.php';

$nucleo = toba_nucleo::instancia();
$campo = new ReflectionProperty('toba_nucleo', 'solicitud');
$campo->setAccessible(true);
if ($campo->getValue($nucleo) === null) {
	$campo->setValue($nucleo, new toba_solicitud_servicio_rest());
}
