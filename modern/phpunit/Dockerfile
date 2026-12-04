# Runner PHPUnit propio para los tests REST/PHPUnit de proyectos/toba_referencia.
# PHPUnit NO entra en el repo: se instala en /opt/phpunit dentro de la imagen.
# Los tests heredan PHPUnit_Framework_TestCase (PHPUnit <6); se expone via shim.
# Base: php:8.3-cli (mismo digest que modern/docker/toba-3.5.2).
ARG PHP_IMAGE=php@sha256:a59cecda6bd7ba9b117d3f1047963fdd6e04f8a87012401831ef3caf44324f9a
ARG COMPOSER_IMAGE=composer@sha256:5b2137f112f939a92788ceb5e55f54859d9dbf467a44037cf7760bdda949f365
FROM ${COMPOSER_IMAGE} AS composer

FROM ${PHP_IMAGE}
RUN apt-get update \
 && apt-get install -y --no-install-recommends libpq-dev libzip-dev libpng-dev unzip git ca-certificates \
 && docker-php-ext-install pdo_pgsql pgsql zip gd \
 && rm -rf /var/lib/apt/lists/*
COPY --from=composer /usr/bin/composer /usr/bin/composer
ENV COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_NO_INTERACTION=1 COMPOSER_MEMORY_LIMIT=-1
# PHPUnit en copia aislada dentro de la imagen (no en el repo ni en composer.lock).
ARG PHPUNIT_VERSION=7.5.20
RUN mkdir -p /opt/phpunit && cd /opt/phpunit \
 && composer require --dev --no-scripts --no-security-blocking --ignore-platform-req=php "phpunit/phpunit:${PHPUNIT_VERSION}" \
 && composer show phpunit/phpunit | head -3
# PHP 8.1+ prohibe tomar referencia a $GLOBALS (PHPUnit 7.5 Util/Configuration.php:570, caso <var>).
# Los tests de toba_referencia no usan <var> en php-unit.xml: se anula ese caso solo en la copia de la imagen.
RUN sed -i 's|\$target = &\$GLOBALS;|$target = null;|' /opt/phpunit/vendor/phpunit/phpunit/src/Util/Configuration.php \
 && ! grep -q 'target = &$GLOBALS;' /opt/phpunit/vendor/phpunit/phpunit/src/Util/Configuration.php
# PHP 8.0+ reserva "match": PHPUnit 7.5 declara la interfaz Framework/MockObject/Builder/Match. Sin esto,
# cualquier mock (getMockBuilder / getMockForAbstractClass) falla con ParseError en InvocationMocker.php:85.
# Se renombra solo en la copia de la imagen a MatchBuilder (archivo, referencias); el guard final falla si queda alguna.
RUN cd /opt/phpunit/vendor/phpunit/phpunit/src/Framework/MockObject \
 && mv Builder/Match.php Builder/MatchBuilder.php \
 && grep -rlE '\bMatch\b' /opt/phpunit/vendor/phpunit/phpunit/src --include=*.php | xargs sed -i -E 's/\bMatch\b/MatchBuilder/g' \
 && ! grep -rqE '\bMatch\b' /opt/phpunit/vendor/phpunit/phpunit/src --include=*.php \
 && cd /opt/phpunit && composer dump-autoload --no-scripts -q
COPY phpunit-compat.php /opt/phpunit/phpunit-compat.php
COPY phpunit-harness-bootstrap.php /opt/phpunit/phpunit-harness-bootstrap.php
ENV PHPUNIT_BIN=/opt/phpunit/vendor/bin/phpunit
WORKDIR /app
ENTRYPOINT ["php", "-d", "memory_limit=-1", "-d", "auto_prepend_file=/opt/phpunit/phpunit-compat.php", "/opt/phpunit/vendor/bin/phpunit"]
