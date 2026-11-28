SHELL := /usr/bin/env bash

NO_OUT := > /dev/null 2>&1
NO_FAILURE := || true

DOCKER_DIR := docker
CLI_DIR := cli
STATUS_FILE := $(CLI_DIR)/status.json

# If for some reason you don't like 10.5.0.0/16, you can change it here
TOR_SUBNET := 10.5.0.0/16
TOR_NETWORK ?= testing-tor
TOR_IP_PREFIX ?= 10.5.0
TOR_IMAGE ?= testing-tor
WAIT_TIMEOUT ?= 600

export TOR_NETWORK TOR_IP_PREFIX TOR_IMAGE

.PHONY: install install-dev lock-requirements lint nuke up down rebuild print-config

install:
	@pipenv install
	@cd $(DOCKER_DIR) && docker build -t testing-tor .
	@docker volume create testing-tor $(NO_OUT)
	@docker network create testing-tor --subnet $(TOR_SUBNET) $(NO_OUT) $(NO_FAILURE)

up: rebuild
	@docker network inspect "$(TOR_NETWORK)" $(NO_OUT) || docker network create --subnet "$(TOR_SUBNET)" "$(TOR_NETWORK)"
	@docker compose up --pull never --wait --wait-timeout "$(WAIT_TIMEOUT)"

down:
	@docker compose down

rebuild:
	@docker build -t "$(TOR_IMAGE)" "$(DOCKER_DIR)"

print-config:
	@docker compose exec -T auth1 awk -f - /status/dir-authorities < $(DOCKER_DIR)/print-config.awk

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
