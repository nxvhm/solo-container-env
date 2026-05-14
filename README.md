# PHP Dev Stack — All-in-One Docker

## Architecture

Everything runs in **one container** (`dev`) managed by **supervisord**.
Adminer gets its own lightweight container and connects back via `host.docker.internal`.

```
┌─────────────────────────────────────────────────────┐
│  container: dev                                     │
│  ┌──────────┐   ┌──────────┐   ┌─────────────────┐  │
│  │  Nginx   │──▶│ PHP-FPM  │   │  Composer 2     │  │
│  │ :80      │   │ 8.3      │   │  Node.js 22 LTS │  │
│  └──────────┘   └──────────┘   └─────────────────┘  │
│  ┌──────────┐   ┌──────────┐   ┌─────────────────┐  │
│  │PostgreSQL│   │ MariaDB  │   │     Redis       │  │
│  │ :5432    │   │ :3306    │   │     :6379       │  │
│  └──────────┘   └──────────┘   └─────────────────┘  │
└─────────────────────────────────────────────────────┘
       host ports: 8080, 5432, 3306, 6379

┌──────────────────────────────┐
│ container: dev_adminer :8081 │
└──────────────────────────────┘
```

## Host Ports

| Service    | Host port |
|-----------|-----------|
| Nginx/PHP  | **8080**  |
| PostgreSQL | **5432**  |
| MariaDB    | **3306**  |
| Redis      | **6379**  |
| Adminer    | **8081**  |

## Quick Start

```bash
mkdir -p src/public
echo "<?php phpinfo();" > src/public/index.php

docker compose up -d --build

# Verify all 5 services are running
docker compose exec dev supervisorctl status

open http://localhost:8080   # PHP app
open http://localhost:8081   # Adminer
```

## Adminer

Visit http://localhost:8081. Use `host.docker.internal` as the server.

| Field    | PostgreSQL             | MariaDB                |
|----------|----------------------|----------------------|
| System   | PostgreSQL            | MySQL                 |
| Server   | `host.docker.internal`| `host.docker.internal`|
| Username | `app`                 | `app`                 |
| Password | `secret`              | `secret`              |
| Database | `app`                 | `app`                 |

## File Structure

```
.
├── docker-compose.yml
├── Dockerfile                     ← All-in-one image
├── docker-entrypoint.sh           ← DB init on first boot
├── .env                           ← Ports, credentials, Xdebug
├── src/                           ← Your project code
│   └── public/index.php
├── config/
│   ├── supervisord.conf           ← Process manager for all services
│   ├── nginx/default.conf         ← Vhost (Unix socket to PHP-FPM)
│   ├── php/php.ini
│   ├── php/xdebug.ini
│   ├── php/www.conf               ← PHP-FPM pool
│   └── redis/redis.conf
└── initdb/                        ← Optional seed SQL (see docker-compose)
```

## Common Commands

```bash
# Shell
docker compose exec dev bash

# Service management
docker compose exec dev supervisorctl status
docker compose exec dev supervisorctl restart php-fpm
docker compose exec dev supervisorctl restart nginx

# PHP / Composer / Node
docker compose exec dev php artisan migrate
docker compose exec dev composer install
docker compose exec dev npm install

# DB clients
docker compose exec dev psql -U app -d app
docker compose exec dev mysql -u app -psecret app
docker compose exec dev redis-cli
```

## Xdebug (VS Code)

`.vscode/launch.json`:
```json
{
  "version": "0.2.0",
  "configurations": [{
    "name": "Listen for Xdebug",
    "type": "php",
    "request": "launch",
    "port": 9003,
    "pathMappings": { "/var/www": "${workspaceFolder}/src" }
  }]
}
```

Disable for CLI: `XDEBUG_MODE=off docker compose exec dev php ...`

## Cleanup

```bash
docker compose down        # stop, keep data volumes
docker compose down -v     # stop + wipe DB data
```
