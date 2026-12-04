# zot registry: make help
SHELL := /bin/sh
COMPOSE ?= docker compose
URL     ?= http://127.0.0.1:5000
IMAGE   ?= ghcr.io/project-zot/zot:$${ZOT_TAG:-latest}

.DEFAULT_GOAL := help
.PHONY: help up down restart pull update ps logs check health catalog tags du serve unserve

help: ## list the targets
	@grep -E "^[a-z-]+:.*## " $(MAKEFILE_LIST) | awk -F ":.*## " "{printf \"  %-9s %s\\n\", \$$1, \$$2}"

up: check ## start (or recreate after a config change) and wait for /v2/
	$(COMPOSE) up -d --remove-orphans
	@$(MAKE) --no-print-directory health

down: ## stop and remove the container (the images on /var/lib/registry stay)
	$(COMPOSE) down

restart: check ## restart zot, e.g. after editing config.json
	$(COMPOSE) up -d --force-recreate
	@$(MAKE) --no-print-directory health

pull: ## fetch a newer zot image
	$(COMPOSE) pull

update: pull up ## pull a newer zot and recreate if it changed
	docker image prune -f

ps: ## container status
	$(COMPOSE) ps

logs: ## follow the logs
	$(COMPOSE) logs -f --tail 100

check: ## validate config.json with zot itself
	@docker run --rm -v "$(CURDIR)/config.json:/etc/zot/config.json:ro" $(IMAGE) verify /etc/zot/config.json >/dev/null && echo "config.json: ok"

health: ## wait up to 60 s for the registry API to answer
	@i=0; until curl -fsS -o /dev/null $(URL)/v2/; do i=$$((i+1)); [ $$i -ge 30 ] && { echo "zot is not answering"; exit 1; }; sleep 2; done; echo "zot is up: $(URL)/v2/"

catalog: ## list the repositories
	@curl -fsS $(URL)/v2/_catalog | jq -r ".repositories[]"

tags: ## list a repository's tags: make tags REPO=atlas
	@curl -fsS $(URL)/v2/$(REPO)/tags/list | jq -r ".tags[]"

du: ## disk use of the registry
	@df -h /var/lib/registry; sudo du -sh /var/lib/registry/* 2>/dev/null

serve: ## publish on the tailnet over HTTPS (tailscale serve)
	sudo tailscale serve --bg $(URL)
	@echo "available at: https://$$(tailscale serve status --json | jq -r ".Web | keys[0]" | sed "s/:443$$//")"

unserve: ## stop publishing on the tailnet
	sudo tailscale serve --https=443 off
