LOGIN    = iarslan
DATA_PATH = /home/$(LOGIN)/data

COMPOSE  = docker compose -f srcs/docker-compose.yml

all: up

setup:
	@for f in db_password.txt db_root_password.txt credentials.txt; do \
		test -f secrets/$$f || { echo "secrets/$$f is missing: see USER_DOC.md"; exit 1; }; \
	done
	@mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress
	@test -f srcs/.env || cp srcs/.env.example srcs/.env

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
