*This project has been created as part of the 42 curriculum by iarslan.*

# Inception

## Description

Inception sets up a small web infrastructure with Docker Compose inside a virtual machine:
a WordPress site served over HTTPS. Each service runs in its own container, built from
its own Dockerfile on `debian:bookworm` (Debian 12, the penultimate stable Debian).
No ready-made service images are pulled.

```
            HTTPS :443
 browser ──────────────► nginx ──── FastCGI :9000 ───► wordpress (php-fpm) ── SQL :3306 ──► mariadb
                           │                                 │                                │
                           └──── volume "wordpress" ─────────┘                  volume "mariadb"
                                   /home/iarslan/data/wordpress                 /home/iarslan/data/mariadb
          all three containers are on the "inception" bridge network
```

### Sources in this repository

| Path | What it is |
|---|---|
| `Makefile` | Checks the secrets, creates `srcs/.env` and the data folders, then builds and starts everything |
| `srcs/docker-compose.yml` | The three services, the network, the two named volumes and the secrets |
| `srcs/.env.example` | Non-secret settings (domain, user names, ports); copied to `srcs/.env` |
| `srcs/requirements/mariadb` | MariaDB image; its entrypoint creates the database and users on first start |
| `srcs/requirements/wordpress` | php-fpm + WP-CLI image; its entrypoint downloads, configures and installs WordPress |
| `srcs/requirements/nginx` | NGINX image; TLS 1.2/1.3 only, the single entry point on port 443 |
| `secrets/` | Passwords written by hand, never committed (`.gitignore`) |

### Main design choices

- **Debian bookworm** for all images: familiar `apt` packages, and php 8.2 / MariaDB 10.11 are in its main repository.
- **One process per container, as PID 1.** Each entrypoint script prepares the service and ends with `exec`, so
  `mariadbd`, `php-fpm8.2 -F` and `nginx -g 'daemon off;'` replace the shell. They then receive Docker's stop
  signal directly. There is no `tail -f`, `sleep infinity` or loop.
- **Setup at first start, not at build time**: the database and the WordPress files live in volumes, which only
  exist when the container runs. The scripts check what is already there, so a restart does not redo the setup.
- **Passwords are written by hand** into `secrets/` and given to the containers as Docker secrets
  (`/run/secrets/...`). `srcs/.env` only holds values that are not secret.
- **Ports in `.env`**: `WP_PORT` (php-fpm) and `DB_PORT` (MariaDB) are read by the entrypoints and the NGINX
  config template on every start, so changing them only needs `make`.
- **Health check**: WordPress waits until MariaDB answers (`depends_on: condition: service_healthy`).
- **Restart policy** `unless-stopped`: a container that crashes is started again.

### Virtual Machines vs Docker

A virtual machine emulates hardware and runs a full guest kernel. It is strongly isolated but heavy: it takes
gigabytes and boots in tens of seconds. A Docker container is a normal process on the host kernel, isolated with
namespaces (its own view of processes, network and filesystem) and limited with cgroups. It starts in
milliseconds and its image only holds the application and its libraries. The isolation is weaker because the
kernel is shared. Here the VM gives a clean, identical machine to work and defend on, and Docker splits the
services inside it.

### Secrets vs Environment Variables

Environment variables are easy to use, but they are visible in `docker inspect`, in `/proc/<pid>/environ` and
to every child process, and they often end up in logs. Docker secrets are files mounted read-only in
`/run/secrets/` inside only the containers that are granted them, and they do not show in `docker inspect`.
This project keeps settings (domain, user names, ports) in `.env` and passwords in secrets.

### Docker Network vs Host Network

With `network: host` a container uses the host's network stack directly: no isolation, and every port it opens
is open on the host. A user-defined bridge network (`inception`) gives the containers a private network with
built-in DNS, so they reach each other by service name (`mariadb`, `wordpress`). Only what is published with
`ports:` is reachable from outside, here only NGINX on 443.

### Docker Volumes vs Bind Mounts

A bind mount maps a host path into a container. It depends on the host's directory layout and Docker does not
manage it. A named volume is created and managed by Docker (`docker volume ls/inspect/rm`), has a name the
services refer to, and is filled from the image the first time it is used. The subject requires named volumes
whose data is in `/home/iarslan/data`. The volumes therefore use the `local` driver with
`type: none, o: bind, device: /home/iarslan/data/...`. They remain named volumes, and their data is stored in
that folder.

## Instructions

Requirements: a Linux machine (the VM) with Docker Engine and the Compose plugin, `make`, and a user who can use
Docker. Add the domain to `/etc/hosts`:

```
127.0.0.1 iarslan.42.fr
```

Then, from the repository root, write the passwords (see [USER_DOC.md](USER_DOC.md#credentials)) and run make:

```
make          # create .env and data folders, build the images, start the containers
make down     # stop and remove the containers (data stays)
make fclean   # also remove images, volumes and the data in /home/iarslan/data (asks for sudo)
make re       # fclean then make
```

Open https://iarslan.42.fr and accept the self-signed certificate. The passwords are in `secrets/credentials.txt`.
More detail: [USER_DOC.md](USER_DOC.md) for using the stack, [DEV_DOC.md](DEV_DOC.md) for working on it.

## Resources

- Docker documentation: https://docs.docker.com/ (Dockerfile reference, Compose file reference,
  [Compose secrets](https://docs.docker.com/compose/how-tos/use-secrets/), volumes, networking)
- Docker best practices for Dockerfiles: https://docs.docker.com/build/building/best-practices/
- NGINX docs, `ngx_http_ssl_module` and `ngx_http_fastcgi_module`: https://nginx.org/en/docs/
- MariaDB Knowledge Base, `mariadb-install-db` and `mariadbd --bootstrap`: https://mariadb.com/kb/
- WP-CLI commands (`core download`, `config create`, `core install`, `user create`): https://developer.wordpress.org/cli/commands/
- PID 1 in containers and signal handling: https://docs.docker.com/reference/dockerfile/#entrypoint

### Use of AI

Claude (Anthropic) was used as an assistant for:
- the VM setup scripts used during development (unattended Debian install in VirtualBox, Docker installation);
- a first version of the Dockerfiles, entrypoint scripts, `docker-compose.yml` and `Makefile`, which I then
  tested, read line by line and adjusted;
- drafting this README, USER_DOC.md and DEV_DOC.md.

Every file was reviewed and tested by me in the VM; I can explain each line.
