# Baseline runner para SIU-Toba v3.4.3 (composer.lock: Symfony 6.4 => PHP >=8.1; php >=7.3 declarado).
# Se usa php:8.2-cli (digest fijado). Build desde el worktree separado del tag v3.4.3.
ARG PHP_IMAGE=php@sha256:82eed64c00d19d2903de7f2ee86d37a9e960d4870947dc16c2f555594f472cbd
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
