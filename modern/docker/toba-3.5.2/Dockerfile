# Baseline runner para SIU-Toba v3.5.2 (composer.json: php >=8.3, ext-curl, ext-mbstring).
# Imagen base fijada por digest (php:8.3-cli). Composer fijado por digest (composer:2).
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
COPY ini.ini /usr/local/etc/php/conf.d/90-toba.ini
WORKDIR /app
