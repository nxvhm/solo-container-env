#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────────────────────────────────────
# Detect installed PostgreSQL version dynamically
# ─────────────────────────────────────────────────────────────────────────────
PG_VERSION=$(ls /usr/lib/postgresql/ | sort -V | tail -1)
export PG_VERSION
echo "[entrypoint] PostgreSQL version: $PG_VERSION"

# ─────────────────────────────────────────────────────────────────────────────
# PostgreSQL — initialise data directory on first boot
# ─────────────────────────────────────────────────────────────────────────────
PGDATA=/var/lib/postgresql/data

if [ ! -s "$PGDATA/PG_VERSION" ]; then
    echo "[entrypoint] Initialising PostgreSQL cluster..."
    su -c "/usr/lib/postgresql/$PG_VERSION/bin/initdb -D $PGDATA --auth-host=md5 --auth-local=trust" postgres

    # Start postgres temporarily for user/db setup
    su -c "/usr/lib/postgresql/$PG_VERSION/bin/pg_ctl -D $PGDATA -w start" postgres

    su -c "psql -v ON_ERROR_STOP=1 --username postgres" postgres <<-EOSQL
        CREATE USER "${POSTGRES_USER}" WITH PASSWORD '${POSTGRES_PASSWORD}' CREATEDB;
        CREATE DATABASE "${POSTGRES_DB}" OWNER "${POSTGRES_USER}";
        \c "${POSTGRES_DB}"
        CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
        CREATE EXTENSION IF NOT EXISTS "pgcrypto";
        CREATE EXTENSION IF NOT EXISTS "pg_trgm";
EOSQL

    # Run optional user init SQL
    if [ -f /docker-entrypoint-initdb.d/postgres-init.sql ]; then
        su -c "psql -U ${POSTGRES_USER} -d ${POSTGRES_DB} -f /docker-entrypoint-initdb.d/postgres-init.sql" postgres
    fi

    su -c "/usr/lib/postgresql/$PG_VERSION/bin/pg_ctl -D $PGDATA -w stop" postgres
    echo "[entrypoint] PostgreSQL initialised."
else
    echo "[entrypoint] PostgreSQL data directory exists, skipping init."
fi

# ─────────────────────────────────────────────────────────────────────────────
# MariaDB — initialise on first boot
# ─────────────────────────────────────────────────────────────────────────────
MYSQL_DATADIR=/var/lib/mysql

if [ ! -d "$MYSQL_DATADIR/mysql" ]; then
    echo "[entrypoint] Initialising MariaDB..."
    mysql_install_db --user=mysql --datadir="$MYSQL_DATADIR" > /dev/null

    # Start MariaDB temporarily
    mysqld_safe --skip-networking &
    MYSQL_PID=$!

    # Wait for socket
    for i in $(seq 1 30); do
        if mysqladmin ping --silent 2>/dev/null; then break; fi
        sleep 1
    done

    mysql --protocol=socket -u root <<-EOSQL
        ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASSWORD}';
        CREATE DATABASE IF NOT EXISTS \`${MYSQL_DB}\`;
        CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${MYSQL_PASSWORD}';
        GRANT ALL PRIVILEGES ON \`${MYSQL_DB}\`.* TO '${MYSQL_USER}'@'%';
        FLUSH PRIVILEGES;
EOSQL

    # Run optional user init SQL
    if [ -f /docker-entrypoint-initdb.d/mysql-init.sql ]; then
        mysql -u root -p"${MYSQL_ROOT_PASSWORD}" "${MYSQL_DB}" \
            < /docker-entrypoint-initdb.d/mysql-init.sql
    fi

    kill "$MYSQL_PID"
    wait "$MYSQL_PID" 2>/dev/null || true
    echo "[entrypoint] MariaDB initialised."
else
    echo "[entrypoint] MariaDB data directory exists, skipping init."
fi

# ─────────────────────────────────────────────────────────────────────────────
# TLS — generate self-signed certificate on first boot
# ─────────────────────────────────────────────────────────────────────────────
SSL_DIR=/etc/nginx/ssl
SSL_KEY="$SSL_DIR/server.key"
SSL_CERT="$SSL_DIR/server.crt"

if [ ! -f "$SSL_CERT" ] || [ ! -f "$SSL_KEY" ]; then
    echo "[entrypoint] Generating self-signed TLS certificate..."
    mkdir -p "$SSL_DIR"
    openssl req -x509 -nodes -days 3650 -newkey rsa:2048 \
        -keyout "$SSL_KEY" \
        -out    "$SSL_CERT" \
        -subj   "/C=US/ST=Local/L=Local/O=Dev/CN=dev.local" \
        -addext "subjectAltName=DNS:localhost,DNS:dev.local,IP:127.0.0.1,IP:127.0.10.10"
    chmod 600 "$SSL_KEY"
    echo "[entrypoint] TLS certificate generated."
else
    echo "[entrypoint] TLS certificate already exists, skipping."
fi

echo "[entrypoint] Starting supervisord..."
exec "$@"
