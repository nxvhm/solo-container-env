FROM php:8.3-fpm-bookworm

# ── System dependencies ────────────────────────────────────────────────────
RUN apt-get update && apt-get install -y --no-install-recommends \
    # Process supervisor
    supervisor \
    # Build tools
    build-essential \
    autoconf \
    pkg-config \
    # Common utils
    curl \
    wget \
    git \
    unzip \
    zip \
    gnupg2 \
    ca-certificates \
    lsb-release \
    procps \
    # Nginx
    nginx \
    # PostgreSQL 16
    postgresql \
    postgresql-client \
    # MariaDB
    mariadb-server \
    mariadb-client \
    # Redis
    redis-server \
    # Image processing (Imagick)
    libmagickwand-dev \
    libmagickcore-dev \
    # GD
    libpng-dev \
    libjpeg62-turbo-dev \
    libfreetype6-dev \
    libwebp-dev \
    # XML / SOAP
    libxml2-dev \
    libxslt1-dev \
    # Intl
    libicu-dev \
    # ZIP
    libzip-dev \
    zlib1g-dev \
    # LDAP
    libldap2-dev \
    # PostgreSQL dev headers
    libpq-dev \
    # Misc
    libonig-dev \
    libssl-dev \
    openssl \
    libgmp-dev \
    && rm -rf /var/lib/apt/lists/*

# ── PHP core extensions ────────────────────────────────────────────────────
RUN docker-php-ext-configure gd \
        --with-freetype \
        --with-jpeg \
        --with-webp \
    && docker-php-ext-configure ldap \
        --with-libdir=lib/x86_64-linux-gnu \
    && docker-php-ext-install -j$(nproc) \
        pdo \
        pdo_pgsql \
        pdo_mysql \
        mysqli \
        pgsql \
        mbstring \
        xml \
        xsl \
        soap \
        intl \
        zip \
        gd \
        bcmath \
        opcache \
        ldap \
        pcntl \
        sockets \
        exif \
        fileinfo \
        gmp

# ── PECL extensions ────────────────────────────────────────────────────────
RUN pecl install redis    && docker-php-ext-enable redis
RUN pecl install imagick  && docker-php-ext-enable imagick
RUN pecl install mongodb  && docker-php-ext-enable mongodb
RUN pecl install xdebug   && docker-php-ext-enable xdebug

# ── Composer ──────────────────────────────────────────────────────────────
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

# ── Node.js 22 LTS — copied from official image, no apt/GPG needed ───────────
COPY --from=node:22-bookworm-slim /usr/local/bin/node          /usr/local/bin/node
COPY --from=node:22-bookworm-slim /usr/local/lib/node_modules  /usr/local/lib/node_modules
RUN ln -sf /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -sf /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx

# ── Nginx config ──────────────────────────────────────────────────────────
COPY config/nginx/default.conf /etc/nginx/sites-available/default
RUN ln -sf /etc/nginx/sites-available/default /etc/nginx/sites-enabled/default \
    && rm -f /etc/nginx/sites-enabled/default.bak

# ── PHP config ────────────────────────────────────────────────────────────
COPY config/php/php.ini     /usr/local/etc/php/conf.d/99-custom.ini
COPY config/php/xdebug.ini  /usr/local/etc/php/conf.d/99-xdebug.ini
COPY config/php/www.conf    /usr/local/etc/php-fpm.d/www.conf

# ── Redis config ──────────────────────────────────────────────────────────
COPY config/redis/redis.conf /etc/redis/redis.conf

# ── PostgreSQL setup ──────────────────────────────────────────────────────
# Bookworm ships pg 15; we use the version installed above
ENV PGDATA=/var/lib/postgresql/data
RUN mkdir -p "$PGDATA" && chown -R postgres:postgres "$PGDATA"

# ── MariaDB setup ─────────────────────────────────────────────────────────
RUN mkdir -p /var/run/mysqld && chown -R mysql:mysql /var/run/mysqld \
    && chmod 777 /var/run/mysqld

# ── Supervisord config ────────────────────────────────────────────────────
COPY config/supervisord.conf /etc/supervisor/conf.d/supervisord.conf

# ── Entrypoint (initialises DBs on first boot) ────────────────────────────
COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

# ── Runtime dirs ──────────────────────────────────────────────────────────
RUN mkdir -p /var/log/supervisor \
             /var/log/nginx \
             /run/php \
             /var/www

WORKDIR /var/www

EXPOSE 80 443 5432 3306 6379

ENTRYPOINT ["/usr/local/bin/docker-entrypoint.sh"]
CMD ["/usr/bin/supervisord", "-n", "-c", "/etc/supervisor/conf.d/supervisord.conf"]
