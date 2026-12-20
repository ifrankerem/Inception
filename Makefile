DATA_PATH = /home/iarslan/data
COMPOSE   = docker compose -f srcs/docker-compose.yml

all: up

up:
	mkdir -p $(DATA_PATH)/mariadb $(DATA_PATH)/wordpress
	test -f srcs/.env || cp srcs/.env.example srcs/.env
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

stop:
	$(COMPOSE) stop

start:
	$(COMPOSE) start

clean:
	-$(COMPOSE) down --rmi all --volumes

fclean: clean
	sudo rm -rf $(DATA_PATH)

re: fclean all

.PHONY: all up down stop start clean fclean re
