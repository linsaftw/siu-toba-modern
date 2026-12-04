<?php
declare(strict_types=1);

use SIUToba\rest\lib\rest_hidratador;
use SIUToba\rest\rest;


/**
 * @description Operaciones sobre Deportes de las personas
 */
class recurso_deportes implements SIUToba\rest\lib\modelable
{

	public static function _get_modelos(): array
	{
		return $models = array(
			'Deporte' => array(
				'deporte'	=> array(	'type' => 'integer'),
				'dia'		=> array(	'type' => 'string', 
										'_mapeo' => 'dia_semana'),
				'hora_inicio'	=>	array('type' => 'string'),
				'hora_fin'	=>	array('type' => 'string')
			)

		);
	}

     /**
     * Se consume en GET /personas/{id}/deportes
     * @summary Retorna todos los deportes que practica la persona.
	 * @responses 200 array {"$ref":"Deporte"}
     * @responses 404 No se pudo encontrar a la persona
     */
    function get_list($id_persona): void
    {
		//una persona inexistente no es una lista vacia: la spec declara 404 (contratos-api.md, seccion 5)
		$persona = new modelo_persona($id_persona);
		if (! $persona->get_datos()) {
			rest::response()->get(false);
			return;
		}
		//si estuviese en el padre, se llamaria como get_deportes_list
		$deportes = modelo_persona::get_deportes($id_persona);
	    $deportes_vista = rest_hidratador::hidratar(current($this->_get_modelos()), $deportes);
		rest::response()->get($deportes_vista);
    }

}