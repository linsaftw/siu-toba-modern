<?php
class toba_session_handler
{
    /**
     * Endurecimiento de la cookie de sesion (perfil por defecto).
     * Cada valor puede sobrescribirse con la variable de entorno TOBA_SESSION_COOKIE_* (ej.: TOBA_SESSION_COOKIE_SAMESITE=
     * vacio restablece el comportamiento anterior, sin atributo SameSite). Ver MODIFICACIONES.md.
     */
    protected $security_settings = array(
        'session.cookie_httponly' => '1',
        'session.cookie_samesite' => 'Lax',
    );
    protected $default_settings = array();
    protected $settings = array();

    function __construct()
    {}

    /**
     * Retorna los seteos de seguridad de la cookie. Secure solo se activa si la solicitud llega por HTTPS.
     * @return array
     */
    protected function get_security_settings()
    {
        $seguridad = $this->security_settings;
        $https = (! empty($_SERVER['HTTPS']) && strtolower($_SERVER['HTTPS']) !== 'off');
        $seguridad['session.cookie_secure'] = $https ? '1' : '0';
        return $seguridad;
    }

    /**
     * Lee valores de los seteos desde env
     */
    function read_env_settings()
    {
        $env_vars = \array_keys(\array_merge($this->get_security_settings(), $this->default_settings));
        foreach($env_vars as $clave) {
            $usable_env_name = \str_replace('.', '_', $clave);
            $search_key = \strtoupper('toba_'. $usable_env_name);
            $value = \getenv($search_key);
            if (false !== $value) {            //Esperemos que no haya booleans
                $this->settings[$clave] = $value;
            }
        }
    }

    /**
     * Fija los valores indicados por el handler en php.ini
     */
    function configure_settings()
    {
        $confs = \array_merge($this->get_security_settings(), $this->default_settings, $this->settings);
        foreach($confs as $key => $value) {
            \ini_set($key, $value);
        }
    }

    /**
     * Retorna un arreglo con los parametros configurados
     * @return array
     */
    function get_options()
    {
        $confs = \array_merge($this->get_security_settings(), $this->default_settings, $this->settings);
        return $confs;
    }
}
?>