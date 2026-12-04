<?php
// Sonda de ABI PHP: carga UN archivo del arbol y vuelca las firmas publicas de lo que declara.
// Uso: php abi_probe.php <raiz_montada> <ruta_relativa>
// Salida: JSON canonico (claves ordenadas) con clases, interfaces, traits y funciones declaradas en ese archivo.
// Solo firmas (nombres, visibilidad, tipos, opcionales, defaults escalares). No incluye numeros de linea ni cuerpos.
// Sin efectos de red ni escritura: se ejecuta con --network none y la raiz montada en solo lectura.
declare(strict_types=0);
error_reporting(E_ALL);

$raiz = rtrim($argv[1] ?? '', '/');
$rel = ltrim($argv[2] ?? '', '/');
$ruta = $raiz . '/' . $rel;

if (!is_file($ruta)) {
	echo json_encode(['archivo' => $rel, 'estado' => 'AUSENTE'], JSON_UNESCAPED_SLASHES), "\n";
	exit(0);
}

// Autocarga por mapa de clases (ABI_CLASSMAP: TSV "clase<TAB>ruta_relativa" generado por classmap.sh
// sobre el mismo arbol). Resuelve las dependencias (extends/implements/use) del archivo probado.
$mapa = [];
if (($cm = getenv('ABI_CLASSMAP')) && is_file($cm)) {
	foreach (file($cm, FILE_IGNORE_NEW_LINES) as $linea) {
		$partes = explode("\t", $linea, 2);
		if (count($partes) === 2 && !isset($mapa[strtolower($partes[0])])) {
			$mapa[strtolower($partes[0])] = $partes[1];
		}
	}
}
spl_autoload_register(function (string $clase) use ($mapa, $raiz, $rel) {
	$k = strtolower(ltrim($clase, '\\'));
	if (isset($mapa[$k]) && $mapa[$k] !== $rel && is_file($raiz . '/' . $mapa[$k])) {
		require_once $raiz . '/' . $mapa[$k];
	}
});

// Precargas opcionales (argv[3..]): clases base que el archivo necesita; no se reportan.
foreach (array_slice($argv, 3) as $pre) {
	require_once $raiz . '/' . ltrim($pre, '/');
}
$antes_c = get_declared_classes();
$antes_i = get_declared_interfaces();
$antes_t = get_declared_traits();
$antes_f = get_defined_functions()['user'];

require_once $ruta;

$real = realpath($ruta);
$valor = function ($v) {
	if (is_scalar($v) || $v === null) {
		return $v;
	}
	if (is_array($v)) {
		return array_map(fn ($x) => is_scalar($x) || $x === null ? $x : gettype($x), $v);
	}
	return gettype($v);
};
$param = function (ReflectionParameter $p) use ($valor) {
	$d = ['nombre' => $p->getName(), 'tipo' => $p->getType() ? (string) $p->getType() : null,
		'opcional' => $p->isOptional(), 'por_referencia' => $p->isPassedByReference(),
		'variadico' => $p->isVariadic()];
	if ($p->isDefaultValueAvailable()) {
		if ($p->isDefaultValueConstant()) {
			$d['default'] = 'const:' . $p->getDefaultValueConstantName();
		} else {
			try {
				$d['default'] = $valor($p->getDefaultValue());
			} catch (Throwable $e) {
				$d['default'] = 'NO_EVALUABLE';
			}
		}
	}
	return $d;
};
$metodo = function (ReflectionMethod $m) use ($param) {
	$params = array_map($param, $m->getParameters());
	return ['nombre' => $m->getName(), 'visibilidad' => $m->isPrivate() ? 'private' : ($m->isProtected() ? 'protected' : 'public'),
		'static' => $m->isStatic(), 'abstract' => $m->isAbstract(), 'final' => $m->isFinal(),
		'retorno' => $m->getReturnType() ? (string) $m->getReturnType() : null, 'parametros' => $params];
};
$clase = function (ReflectionClass $rc) use ($metodo, $valor) {
	$n = $rc->getName();
	$metodos = [];
	foreach ($rc->getMethods() as $m) {
		if ($m->getDeclaringClass()->getName() === $n) {
			$metodos[] = $metodo($m);
		}
	}
	$props = [];
	// Un default que depende de una clase ausente (p. ej. ioncube) no es evaluable: se marca, no aborta la sonda.
	try {
		$defaults = $rc->getDefaultProperties();
		$evaluable = true;
	} catch (Throwable $e) {
		$defaults = [];
		$evaluable = false;
	}
	foreach ($rc->getProperties() as $pr) {
		if ($pr->getDeclaringClass()->getName() !== $n) {
			continue;
		}
		$props[] = ['nombre' => $pr->getName(), 'visibilidad' => $pr->isPrivate() ? 'private' : ($pr->isProtected() ? 'protected' : 'public'),
			'static' => $pr->isStatic(), 'tipo' => $pr->getType() ? (string) $pr->getType() : null,
			'default' => !$evaluable ? 'NO_EVALUABLE' : (array_key_exists($pr->getName(), $defaults) ? $valor($defaults[$pr->getName()]) : null)];
	}
	$consts = [];
	foreach ($rc->getReflectionConstants() as $c) {
		if ($c->getDeclaringClass()->getName() === $n) {
			try {
				$cv = $valor($c->getValue());
			} catch (Throwable $e) {
				$cv = 'NO_EVALUABLE';
			}
			$consts[] = ['nombre' => $c->getName(), 'valor' => $cv];
		}
	}
	return ['nombre' => $n, 'tipo' => $rc->isInterface() ? 'interface' : ($rc->isTrait() ? 'trait' : ($rc->isEnum() ? 'enum' : 'class')),
		'abstract' => $rc->isAbstract(), 'final' => $rc->isFinal(),
		'padre' => $rc->getParentClass() ? $rc->getParentClass()->getName() : null,
		'interfaces' => array_values(array_diff($rc->getInterfaceNames(), $rc->getParentClass() ? $rc->getParentClass()->getInterfaceNames() : [])),
		'constantes' => $consts, 'propiedades' => $props, 'metodos' => $metodos];
};

$resultado = ['archivo' => $rel, 'estado' => 'OK', 'clases' => [], 'funciones' => []];
$nuevas = array_merge(
	array_diff(get_declared_classes(), $antes_c),
	array_diff(get_declared_interfaces(), $antes_i),
	array_diff(get_declared_traits(), $antes_t)
);
foreach ($nuevas as $nombre) {
	$rc = new ReflectionClass($nombre);
	if ($rc->getFileName() === $real) {
		$resultado['clases'][] = $clase($rc);
	}
}
foreach (array_diff(get_defined_functions()['user'], $antes_f) as $fn) {
	$rf = new ReflectionFunction($fn);
	if ($rf->getFileName() === $real) {
		$resultado['funciones'][] = ['nombre' => $fn,
			'retorno' => $rf->getReturnType() ? (string) $rf->getReturnType() : null,
			'parametros' => array_map($param, $rf->getParameters())];
	}
}
usort($resultado['clases'], fn ($a, $b) => strcmp($a['nombre'], $b['nombre']));
usort($resultado['funciones'], fn ($a, $b) => strcmp($a['nombre'], $b['nombre']));
echo json_encode($resultado, JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_PRETTY_PRINT), "\n";
