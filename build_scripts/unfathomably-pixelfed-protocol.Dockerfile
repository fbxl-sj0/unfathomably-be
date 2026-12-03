# Project: Unfathomably stock protocol qualification
# File: unfathomably-pixelfed-protocol.Dockerfile
# Purpose: Run unchanged Pixelfed application code without rebuilding codecs.
# Responsibilities: Stock PHP dependencies and distribution media libraries.
# This image does not qualify Pixelfed's custom codec builds or photograph UX.
FROM serversideup/php:8.5-frankenphp

USER root
WORKDIR /var/www/html

RUN apt-get update \
    && apt-get install -y --no-install-recommends unzip libvips-tools ffmpeg \
    && rm -rf /var/lib/apt/lists/* \
    && install-php-extensions bcmath curl exif gd imagick intl mbstring xml zip pdo_mysql redis ffi \
    && printf 'ffi.enable=true\n' > /usr/local/etc/php/conf.d/zz-pixelfed-protocol.ini

COPY --chown=www-data:www-data . /var/www/html

RUN COMPOSER_MEMORY_LIMIT=512M composer install \
        --no-dev --prefer-dist --no-interaction --no-ansi --optimize-autoloader \
    && chown -R www-data:www-data storage bootstrap/cache

USER www-data
EXPOSE 8080

# Use the ordinary Laravel HTTP entry point. The external smoke proxy owns TLS
# and the worker container invokes the same stock artisan Horizon command.
CMD ["php", "artisan", "serve", "--host=0.0.0.0", "--port=8080", "--no-reload"]

# end of unfathomably-pixelfed-protocol.Dockerfile
