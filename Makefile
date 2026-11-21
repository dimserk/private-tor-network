SHELL := /usr/bin/env bash

.PHONY: install install-dev lock-requirements lint nuke compose-up compose-logs compose-down compose-nuke print-config

NO_OUT := > /dev/null 2>&1
NO_FAILURE := || true

DOCKER_DIR := docker
CLI_DIR := cli
COMPOSE := docker compose
STATUS_FILE := $(CLI_DIR)/status.json

# If for some reason you don't like 10.5.0.0/16, you can change it here
TOR_SUBNET := 10.5.0.0/16
SERVER_IP ?= 127.0.0.1

install:
	@pipenv install
	@cd $(DOCKER_DIR) && docker build -t testing-tor .
	@docker volume create testing-tor $(NO_OUT)
	@docker network create testing-tor --subnet $(TOR_SUBNET) $(NO_OUT) $(NO_FAILURE)

install-dev:
	@pipenv install --dev

lock-requirements:
	@pipenv requirements > requirements.txt

lint:
	@pipenv run black --line-length=160 $(CLI_DIR)
	@pipenv run isort --profile=black $(CLI_DIR)

nuke:
	@docker ps | grep -oP testing-tor-.+ | xargs docker kill
	@docker ps -a | grep -oP testing-tor-.+ | xargs docker rm
	@docker volume rm testing-tor
	@rm $(STATUS_FILE)

compose-up:
	@$(COMPOSE) up -d --wait

compose-logs:
	@$(COMPOSE) logs -f

compose-down:
	@$(COMPOSE) down

compose-nuke:
	@set -e; \
	read -r -p "Remove Compose containers, keys, configuration and authority records? [y/N] " confirm; \
	if [[ "$${confirm}" != "y" && "$${confirm}" != "Y" ]]; then \
		echo "Aborted."; \
		exit 0; \
	fi; \
	$(COMPOSE) down -v; \
	if [[ -n "$$(docker ps -aq --filter volume=testing-tor)" ]]; then \
		docker run --rm --network none --entrypoint /opt/prepare.sh --volume testing-tor:/status testing-tor; \
		echo "The testing-tor volume is still used by other containers; kept it and removed Compose authority records."; \
		exit 0; \
	fi; \
	if docker volume inspect testing-tor >/dev/null 2>&1; then \
		docker volume rm testing-tor; \
	fi

print-config:
	@docker run --rm --network none --volume testing-tor:/status:ro --entrypoint awk testing-tor \
		-v address="$(SERVER_IP)" ' \
		BEGIN { \
			print "directoryAuthorities = ["; \
		} \
		/^DirAuthority / { \
			if (count++) print "    },"; \
			or_port = $$3; \
			sub(/^orport=/, "", or_port); \
			v3_ident = $$5; \
			sub(/^v3ident=/, "", v3_ident); \
			split($$6, endpoint, ":"); \
			print "    {"; \
			printf "        nickname = \"%s\"\n", $$2; \
			printf "        orPort = %s\n", or_port; \
			printf "        v3Ident = \"%s\"\n", v3_ident; \
			printf "        dirPort = %s\n", endpoint[2]; \
			printf "        relayFingerprint = \"%s\"\n", $$NF; \
			printf "        address = \"%s\"\n", address; \
		} \
		END { \
			if (count) print "    }"; \
			print "]"; \
		}' /status/dir-authorities
