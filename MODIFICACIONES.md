# Registro de modificaciones (rama modernization/nucleo)

Registro de cambios sobre el codigo heredado de SIU-Toba, con la licencia del proyecto
(ver `licencia.txt`). Cada entrada indica archivo, cambio y motivo.

## 2026-12-03 — Deprecaciones PHP 8.2/8.3 en php/nucleo y php/modelo

Herramienta: `modern/scripts/deprec-scan.sh` (lint `php -l` + carga de clases del mapa
`toba_autoload` + heuristica de propiedades dinamicas) ejecutada en `php:8.3-cli` fijado por digest.

Cambios (solo declaraciones de propiedad; sin cambios de logica):

- `php/nucleo/lib/salidas/toba_imagen_captcha_empty.php`: `public $display_value;` (creacion dinamica de propiedad, PHP 8.2).
- `php/nucleo/lib/salidas/toba_vista_xslfo.php`: `public $texto_pie;` (idem).
- `php/nucleo/toba_solicitud.php`: `protected $zona;` en la clase abstracta (las subclases de solicitud
  que no la declaran la creaban dinamicamente; `toba_solicitud_web` ya la declaraba protected).
- `php/nucleo/componentes/interface/toba_ei_calendario.php` (clase `calendario`): `public $eventID;` y `public $eventUrl;`.
- `php/modelo/info/toba_catalogo_items_base.php`: `public $raices_de_objeto;`.
- `php/modelo/personalizacion/recuperador/toba_recuperador.php`: `protected $proyecto;` en la clase abstracta.

Nota de visibilidad: una propiedad dinamica es siempre publica. Donde se declara `public` se conserva
la visibilidad observable. En `toba_solicitud` y `toba_recuperador` la declaracion es `protected` porque
las subclases ya la declaran protected (PHP no permite reducir visibilidad en el hijo); no hay acceso
externo a esas propiedades en php/ ni en proyectos/ (verificado con rg).

Falsos positivos de la heuristica (no tocados): `toba_logger` (`proyecto_actual`, `modo_salida`) estan
declaradas en el trait `toba_basic_logger`.
