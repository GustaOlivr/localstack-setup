.PHONY: build up down restart logs ps purge queues topics

# Constrói as imagens e sobe os containers em modo detached
build:
	docker compose up --build -d

# Sobe os containers
up:
	docker compose up -d

# Para e remove os containers
down:
	docker compose down

# Reinicia os containers
restart: down build

up-localstack:
	@docker compose -f docker-compose-dev.yml --profile sqs up -d

down-localstack:
	@docker compose -f docker-compose-dev.yml --profile sqs down

logs-localstack:
	@docker compose -f docker-compose-dev.yml logs -f localstack

ps-localstack:
	@docker compose -f docker-compose-dev.yml ps

purge-localstack:
	@rm -rf localstack/volume && mkdir -p localstack/volume

queues-localstack:
	@docker exec -it localstack awslocal sqs list-queues || true

topics-localstack:
	@docker exec -it localstack awslocal sns list-topics || true
