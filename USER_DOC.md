# User documentation

## What the stack provides

| Service | Container | What it does |
|---|---|---|
| NGINX | `nginx` | The only door in: serves the site over HTTPS (TLS 1.2/1.3) on port 443 |
| WordPress | `wordpress` | The website and its admin panel, run by php-fpm |
| MariaDB | `mariadb` | The database that stores posts, users and settings |

The site's files and the database are kept in `/home/iarslan/data`, so they survive restarts.

## Start and stop

From the repository root:

| Command | Effect |
|---|---|
| `make` | Build and start everything (first run also creates `srcs/.env` and the data folders) |
| `make stop` / `make start` | Pause / resume the containers |
| `make down` | Stop and remove the containers; the data stays |
| `make fclean` | Remove everything, **including the site's data** (asks for the sudo password) |

## Access the website and the admin panel

The machine must resolve the domain: `/etc/hosts` contains `127.0.0.1 iarslan.42.fr`.

- Website: https://iarslan.42.fr
- Admin panel: https://iarslan.42.fr/wp-admin

The certificate is self-signed, so the browser shows a warning the first time: choose *Advanced* → *Accept the
risk and continue*.

## Credentials

Write the passwords before the first `make`, in the `secrets/` folder at the repository root. This folder is
never committed to git; `make` stops if a file is missing.

```
mkdir -p secrets
printf 'dbpass' > secrets/db_password.txt
printf 'rootpass' > secrets/db_root_password.txt
printf 'WP_ADMIN_PASSWORD=adminpass\nWP_USER_PASSWORD=writerpass\n' > secrets/credentials.txt
```

| File | Contains |
|---|---|
| `secrets/credentials.txt` | `WP_ADMIN_PASSWORD` (user `iarslan`, administrator) and `WP_USER_PASSWORD` (user `writer`, author) |
| `secrets/db_password.txt` | Password of the database user `wpuser` |
| `secrets/db_root_password.txt` | Password of the database `root` user |

User names, e-mail addresses and the domain are in `srcs/.env`.

```
cat secrets/credentials.txt
```

To change a password, change it in WordPress (Users → Profile). Editing the files later does not change existing
accounts: the files are only used when the site is installed for the first time. To start over with new
passwords: `make fclean`, write the files again, then `make`.

## Check that everything runs

```
make ps                                   # all three containers "Up", mariadb "(healthy)"
docker logs wordpress                     # setup messages, ends with "Created user" on first run
curl -k https://iarslan.42.fr -o /dev/null -w '%{http_code}\n'    # 200
```

A container that crashes is restarted by Docker automatically (`restart: unless-stopped`).
