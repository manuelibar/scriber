SHELL := /usr/bin/env bash

PRIVATE_DIR := .private
COMPOSE_FILE := $(PRIVATE_DIR)/docker-compose.yml
ENV_FILE := $(PRIVATE_DIR)/.env
COMPOSE := ./scripts/stt-docker-compose.sh
STT_BIN := $(HOME)/.local/bin/stt
SYSTEMD_USER_DIR := $(HOME)/.config/systemd/user

.PHONY: setup private-config install build up down logs doctor test services-install services-start services-stop services-status clean

setup: private-config install services-install
	@echo "STT setup ready. Services are enabled; run 'make services-start' now or log in again."

private-config:
	@mkdir -p $(PRIVATE_DIR)
	@if [[ ! -f $(ENV_FILE) ]]; then \
		printf '%s\n' \
			'STT_WHISPER_MODEL=base.en' \
			'STT_WHISPER_DEVICE=auto' \
			'STT_WHISPER_LANGUAGE=en' \
			'STT_SILENCE_RMS_THRESHOLD=0.0005' \
			'BUILD_CACHE_MODEL=1' > $(ENV_FILE); \
		echo "created $(ENV_FILE)"; \
	else \
		echo "exists: $(ENV_FILE)"; \
	fi
	@if [[ ! -f $(COMPOSE_FILE) ]]; then \
		cp docker-compose.private.yml.example $(COMPOSE_FILE); \
		echo "created $(COMPOSE_FILE)"; \
	else \
		echo "exists: $(COMPOSE_FILE)"; \
	fi

install:
	$(MAKE) -C scriber-client install

build:
	$(MAKE) -C scriber-client build

up: private-config
	$(COMPOSE) up -d --build

down: private-config
	$(COMPOSE) down

logs: private-config
	$(COMPOSE) logs -f stt-server

doctor:
	@if [[ -x "$(STT_BIN)" ]]; then \
		"$(STT_BIN)" doctor; \
	else \
		$(MAKE) -C scriber-client build >/dev/null && ./scriber-client/dist/stt doctor; \
	fi

test:
	$(MAKE) -C scriber-client test
	cd scriber-server && python3 -m compileall -q scriber_server

services-install: private-config install
	@mkdir -p "$(SYSTEMD_USER_DIR)"
	@sed 's|@REPO@|$(CURDIR)|g' systemd/stt-backend.service.in > "$(SYSTEMD_USER_DIR)/stt-backend.service"
	@sed 's|@REPO@|$(CURDIR)|g' systemd/stt-daemon.service.in > "$(SYSTEMD_USER_DIR)/stt-daemon.service"
	systemctl --user daemon-reload
	systemctl --user enable stt-backend.service stt-daemon.service
	@echo "installed user services: stt-backend.service stt-daemon.service"

services-start: services-install
	systemctl --user start stt-backend.service
	systemctl --user restart stt-daemon.service

services-stop:
	-systemctl --user stop stt-daemon.service
	-systemctl --user stop stt-backend.service

services-status:
	systemctl --user status stt-backend.service stt-daemon.service --no-pager

clean:
	$(MAKE) -C scriber-client clean
