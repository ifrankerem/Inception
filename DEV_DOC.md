# Developer documentation

## Set up from scratch

### Prerequisites

- A Debian VM (the project is developed and defended in one) with:
  - Docker Engine and the Docker Compose plugin (`docker compose version`), installed from Docker's apt repository;
  - `make` and `git`;
  - the user in the `docker` group (`sudo usermod -aG docker $USER`, then log out and back in).
- The domain pointing to the VM: `echo '127.0.0.1 iarslan.42.fr' | sudo tee -a /etc/hosts`.

### Configuration files and secrets

Nothing secret is in git. The first `make` (target `setup`) creates what is missing and never overwrites:

| Created | From | Purpose |
|---|---|---|
| `srcs/.env` | copy of `srcs/.env.example` | Domain, data path, database name and user, WordPress users, ports |
| `secrets/db_password.txt` | 20 random characters | MariaDB user `MYSQL_USER` |
| `secrets/db_root_password.txt` | 20 random characters | MariaDB `root` |
| `secrets/credentials.txt` | 2 random passwords | `WP_ADMIN_PASSWORD`, `WP_USER_PASSWORD` |
| `/home/iarslan/data/{mariadb,wordpress}` | `mkdir -p` | Where the named volumes store their data |

`.env` settings:

| Variable | Used by |
|---|---|
| `DOMAIN_NAME` | NGINX `server_name` and certificate, WordPress site URL |
| `DATA_PATH` | Volume folders in `docker-compose.yml` (keep it equal to `DATA_PATH` in the Makefile) |
| `MYSQL_DATABASE`, `MYSQL_USER` | Created by the MariaDB entrypoint, used by WordPress |
| `DB_PORT` | MariaDB listen port; WordPress `DB_HOST` |
| `WP_PORT` | php-fpm listen port; NGINX `fastcgi_pass` |
| `WP_TITLE`, `WP_ADMIN_*`, `WP_USER*` | WordPress install and its two users (admin name must not contain "admin") |

The secrets are declared at the bottom of `srcs/docker-compose.yml` and appear in the containers that need them
as files in `/run/secrets/`.

## Build and launch

```
make            # = setup + docker compose -f srcs/docker-compose.yml up -d --build
```

`--build` rebuilds the images (`mariadb:inception`, `wordpress:inception`, `nginx:inception`) when a Dockerfile
or a file it copies changed. On the first start:

1. `mariadb` initialises an empty data folder (`mariadb-install-db`), runs the SQL that creates the database,
   the user and the root password (`mariadbd --bootstrap`), then `exec mariadbd`.
2. Compose waits until `mariadb` is healthy (`mariadb-admin ping`).
3. `wordpress` downloads WordPress with WP-CLI, writes `wp-config.php`, installs the site, creates the second
   user, then `exec php-fpm8.2 -F`.
4. `nginx` creates a self-signed certificate, fills `conf/inception.conf.template` from `.env` with `envsubst`,
   then `exec nginx -g 'daemon off;'`.

On later starts each step sees its result is already there and skips it.

### Changing a port

Edit `WP_PORT` or `DB_PORT` in `srcs/.env`, then run `make`. Compose re-creates the affected containers. The
entrypoints re-apply the ports on every start: php-fpm's `listen`, WordPress's `DB_HOST`, NGINX's
`fastcgi_pass`, and MariaDB's `--port`. The public port stays 443, as the subject requires.

## Managing containers and volumes

| Command | Effect |
|---|---|
| `make ps` / `make logs` | Status / follow all logs |
| `make stop` / `make start` | Stop / start without removing |
| `make down` | Remove containers and network |
| `make clean` | Also remove images and the named volumes (the data in `DATA_PATH` stays) |
| `make fclean` | Also delete `DATA_PATH` (sudo: MariaDB's files belong to the container's `mysql` user) |
| `make re` | `fclean` + `make` |
| `docker exec -it <container> sh` | Shell inside a container |
| `docker exec -it mariadb mariadb -u root -p` | SQL prompt (password in `secrets/db_root_password.txt`) |
| `docker exec wordpress wp --allow-root user list` | WordPress users |
| `docker volume ls` / `docker volume inspect inception_mariadb` | Named volumes and their host folder |
| `docker network inspect inception_inception` | The bridge network and its containers |

## Where the data is and how it persists

| Named volume | Mounted at | Stored on the host in |
|---|---|---|
| `inception_mariadb` | `/var/lib/mysql` in `mariadb` | `/home/iarslan/data/mariadb` |
| `inception_wordpress` | `/var/www/html` in `wordpress` (and read-only in `nginx`) | `/home/iarslan/data/wordpress` |

They are named volumes using the `local` driver with `type: none, o: bind`. Docker manages them by name, and
their files are written to the folders above. Removing containers (`make down`) or even the volumes
(`make clean`) keeps those folders. Only `make fclean` deletes them.

Images that ship files at a volume's mount point would have them copied into an empty volume on first use.
That is why the MariaDB image empties `/var/lib/mysql` and the NGINX image removes `/var/www/html` at build time.
