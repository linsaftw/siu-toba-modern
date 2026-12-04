<?php
// Shim de compatibilidad: los tests de toba_referencia usan la API PHPUnit 4/5 (PHPUnit_Framework_TestCase).
// PHPUnit 6+ renombro la clase; se crea el alias solo si falta. Cargado con auto_prepend_file.
require_once "/opt/phpunit/vendor/autoload.php";
if (!class_exists("PHPUnit_Framework_TestCase")) {
    class_alias("PHPUnit\\Framework\\TestCase", "PHPUnit_Framework_TestCase");
}
