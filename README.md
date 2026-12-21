*This project has been created as part of the 42 curriculum by iarslan.*

# Inception

## Description

Inception sets up a small web infrastructure with Docker Compose inside a virtual machine:
a WordPress site served over HTTPS. Each service runs in its own container, built from
its own Dockerfile on `debian:bookworm` (Debian 12, the penultimate stable Debian).
No ready-made service images are pulled.

## Project description

### Use of Docker and sources

NGINX, WordPress (php-fpm) and MariaDB each run in their own container. They share one bridge network and
store the site files and the database in two named volumes. Compose builds the three images and starts them;
NGINX on port 443 is the only way in.

| Path | What it is |
|---|---|
| `Makefile` | Creates `srcs/.env` and the data folders, then builds and starts everything |
| `srcs/docker-compose.yml` | The three services, the network, the two named volumes and the secrets |
| `srcs/.env.example` | Non-secret settings (domain, user names, ports); copied to `srcs/.env` |
| `srcs/requirements/mariadb` | MariaDB image; its entrypoint creates the database and users on first start |
| `srcs/requirements/wordpress` | php-fpm + WP-CLI image; its entrypoint downloads, configures and installs WordPress |
| `srcs/requirements/nginx` | NGINX image; TLS 1.2/1.3 only, the single entry point on port 443 |
| `secrets/` | Passwords written by hand, never committed (`.gitignore`) |

### How a container works

A container is an ordinary process that the kernel runs inside its own namespaces. A namespace limits what
a process can see: the PID namespace its process list, the mount namespace its files. Cgroups limit how much
CPU and memory it can use. When `docker run debian:bookworm sleep 1000` starts:

1. Docker (through runc) asks the kernel for new namespaces.
2. The image's files and a new `/proc` are mounted inside the new mount namespace.
3. `sleep` starts: inside it is PID 1, on the host it has an ordinary PID.
4. `ps` inside reads that `/proc`, where the kernel shows process information as files, so it lists only
   the container's processes.

### Main design choices

- **Debian bookworm** for all images: php 8.2 and MariaDB 10.11 are in its main repository.
- **One process per container, as PID 1**: each entrypoint prepares the service and ends with `exec`, so
  `mariadbd`, `php-fpm8.2 -F` and `nginx -g 'daemon off;'` replace the shell and receive Docker's stop signal.
  No `tail -f`, `sleep infinity` or loop.
- **Setup at first start, not at build time**: the database and the WordPress files live in volumes, which only
  exist when the container runs. The scripts skip what is already there.
- **Passwords as Docker secrets**: written by hand into `secrets/`, read from `/run/secrets/`. `srcs/.env` only
  holds values that are not secret.

### Virtual Machines vs Docker

A virtual machine emulates hardware and boots its own kernel: strong isolation, but it takes gigabytes and boots
slowly. A container is a normal process on the host kernel, isolated with namespaces and limited with cgroups: it
starts in milliseconds, but the kernel is shared. Here the VM gives an identical machine to work and defend on,
and Docker separates the services inside it.

### Secrets vs Environment Variables

Environment variables are visible in `docker inspect`, in `/proc/<pid>/environ` and to every child process.
Docker secrets are read-only files in `/run/secrets/`, mounted only in the containers that need them and not
shown by `docker inspect`. Settings (domain, user names, ports) are in `.env`; passwords are secrets.

### Docker Network vs Host Network

With `network: host` a container shares the host's network stack: no isolation, and every port it opens is open
on the host. The `inception` bridge network is private and has built-in DNS, so the containers reach each other
by service name. Only NGINX's port 443 is published.

### Docker Volumes vs Bind Mounts

A bind mount maps a host path into a container, and Docker does not manage it. A named volume is created and
managed by Docker (`docker volume ls/inspect/rm`) and used by name. The subject wants named volumes with their
data in `/home/iarslan/data`, so both volumes use the `local` driver with
`type: none, o: bind, device: /home/iarslan/data/...`: they are still named volumes, stored in that folder.

## Instructions

### Prerequisites

- Docker Engine with the Docker Compose plugin, and a user in the `docker` group.
- `make`.
- `iarslan.42.fr` pointing to `127.0.0.1` in `/etc/hosts`.

### Setup and execution

1. Clone the repository and go to its root.
2. Write the passwords into `secrets/`: `db_password.txt`, `db_root_password.txt` and `credentials.txt`
   (format in [USER_DOC.md](USER_DOC.md#credentials)).
3. Build and start everything in the background:
   ```
   make
   ```
   This creates `srcs/.env` and the data folders in `/home/iarslan/data`, builds the three images and starts
   the containers.
4. Open https://iarslan.42.fr and accept the self-signed certificate.

See [USER_DOC.md](USER_DOC.md) and [DEV_DOC.md](DEV_DOC.md) for usage and development details.

### Maintenance commands

- `make stop` / `make start`: stop the containers / start them again.
- `make down`: remove the containers and the network; the data stays.
- `make clean`: also remove the images and the named volumes; the data folders stay.
- `make fclean`: also delete `/home/iarslan/data` (asks for the sudo password).
- `make re`: `fclean`, then `make`.

## Resources

- Docker documentation: https://docs.docker.com/ (Dockerfile reference, Compose file reference,
  [Compose secrets](https://docs.docker.com/compose/how-tos/use-secrets/), volumes, networking)
- Docker best practices for Dockerfiles: https://docs.docker.com/build/building/best-practices/
- NGINX docs, `ngx_http_ssl_module` and `ngx_http_fastcgi_module`: https://nginx.org/en/docs/
- MariaDB Knowledge Base, `mariadb-install-db` and `mariadbd --bootstrap`: https://mariadb.com/kb/
- WP-CLI commands (`core download`, `config create`, `core install`, `user create`): https://developer.wordpress.org/cli/commands/
- PID 1 in containers and signal handling: https://docs.docker.com/reference/dockerfile/#entrypoint

### AI Usage

Artificial intelligence was used during the development of this project primarily for theoretical
brainstorming, review and debugging. It was used to discuss internal Linux kernel mechanics (such as
the chroot, namespaces and cgroups trinity), explore the architecture of OverlayFS and containerd snapshotters,
review the Dockerfiles, entrypoint scripts, `docker-compose.yml` and `Makefile` I wrote, and identify syntax
errors in shell scripts (specifically regarding variable assignments and whitespace rules).
