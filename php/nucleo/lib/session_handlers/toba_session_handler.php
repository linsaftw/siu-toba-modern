<?php
class toba_session_handler
{
    /**
     * Perfil endurecido de la cookie de sesion. Solo se aplica con TOBA_SESSION_PROFILE=hardened (opt-in).
     * Por defecto (perfil baseline, igual a v3.5.2) no se fija ningun seteo de cookie.
     * Cada seteo puede fijarse individualmente con TOBA_SESSION_COOKIE_HTTPONLY, TOBA_SESSION_COOKIE_SAMESITE
     * y TOBA_SESSION_COOKIE_SECURE; esas variables tienen prioridad sobre el perfil. Ver MODIFICACIONES.md.
     */
    protected $hardened_settings = array(
        'session.cookie_httponly' => '1',
        'session.cookie_samesite' => 'Lax',
    );
    protected $default_settings = array();
    protected $settings = array();

    function __construct()
    {}

    /**
     * Retorna los seteos del perfil de cookie. Con perfil baseline retorna vacio.
     * Con TOBA_SESSION_PROFILE=hardened: HttpOnly, SameSite=Lax y Secure solo si la solicitud llega por HTTPS.
     * @return array
     */
    protected function get_security_settings()
    {
        if (\getenv('TOBA_SESSION_PROFILE') !== 'hardened') {
            return array();
        }
        $seguridad = $this->hardened_settings;
        $https = (! empty($_SERVER['HTTPS']) && strtolower($_SERVER['HTTPS']) !== 'off');
        $seguridad['session.cookie_secure'] = $https ? '1' : '0';
        return $seguridad;
    }

    /**
     * Lee valores de los seteos desde env
     */
    function read_env_settings()
    {
        // Se leen todas las claves de cookie, tambien con perfil baseline, para permitir seteos individuales.
        $claves_cookie = \array_keys($this->hardened_settings);
        $claves_cookie[] = 'session.cookie_secure';
        $env_vars = \array_unique(\array_merge($claves_cookie, \array_keys($this->default_settings)));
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
