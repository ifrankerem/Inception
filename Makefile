LOGIN    = iarslan
DATA_PATH = /home/$(LOGIN)/data

COMPOSE  = docker compose -f srcs/docker-compose.yml
PASSWORD = tr -dc 'A-Za-z0-9' < /dev/urandom | head -c 20

all: up

setup:
	@mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress secrets
	@test -f srcs/.env || cp srcs/.env.example srcs/.env
	@test -f secrets/db_password.txt || $(PASSWORD) > secrets/db_password.txt
	@test -f secrets/db_root_password.txt || $(PASSWORD) > secrets/db_root_password.txt
	@test -f secrets/credentials.txt || printf 'WP_ADMIN_PASSWORD=%s\nWP_USER_PASSWORD=%s\n' \
		"$$($(PASSWORD))" "$$($(PASSWORD))" > secrets/credentials.txt

up: setup
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

stop:
	$(COMPOSE) stop

start:
	$(COMPOSE) start

ps:
	$(COMPOSE) ps

logs:
	$(COMPOSE) logs -f

clean:
	-$(COMPOSE) down --rmi all --volumes

fclean: clean
	sudo rm -rf $(DATA_PATH)

re: fclean all

.PHONY: all setup up down stop start ps logs clean fclean re
