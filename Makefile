# Everything runs in throwaway non-root containers; nothing needs installing on the host.
export DOCKER_UID := $(shell id -u)
export DOCKER_GID := $(shell id -g)

COMPOSE := docker compose

.PHONY: help build test lint hook oracle clean

help: ## Show this help
	@grep -hE '^[a-z][a-z-]*:.*?## ' $(MAKEFILE_LIST) \
		| awk -F':.*?## ' '{printf "  \033[36m%-8s\033[0m %s\n", $$1, $$2}'

build: ## Build the test images
	$(COMPOSE) build test-debian test-alpine

test: build ## Run the tests under mawk (Debian) and busybox awk (Alpine)
	$(COMPOSE) run --rm test-debian
	$(COMPOSE) run --rm test-alpine

lint: build ## Run shellcheck
	$(COMPOSE) run --rm lint

hook: build ## Run the hook through pre-commit at the commit-msg stage
	$(COMPOSE) run --rm hook

oracle: ## Compare the script with release-please's parser on random messages (needs network)
	$(COMPOSE) run --rm oracle

clean: ## Remove the locally built test images
	$(COMPOSE) down --rmi local --remove-orphans
