SHELL := /usr/bin/env bash

PRIVATE_DIR := .private
COMPOSE_FILE := $(PRIVATE_DIR)/docker-compose.yml
ENV_FILE := $(PRIVATE_DIR)/.env
COMPOSE := ./scripts/stt-docker-compose.sh
STT_BIN := $(HOME)/.local/bin/stt

.PHONY: setup private-config install build up down logs daemon doctor test clean

setup: private-config install
	@echo "STT setup ready. Run 'stt start', then 'stt attach [NAME]' in a terminal."

private-config:
	@mkdir -p $(PRIVATE_DIR)
	@if [[ ! -f $(ENV_FILE) ]]; then \
		printf '%s\n' \
			'STT_WHISPER_MODEL=large-v3' \
			'STT_WHISPER_DEVICE=auto' \
			'STT_WHISPER_LANGUAGE=es' \
			'STT_SILENCE_RMS_THRESHOLD=0.0005' \
			'STT_SERVER_HOST=127.0.0.1' \
			'STT_SERVER_PORT=8765' \
			'STT_GPU_COUNT=1' \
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

daemon:
	@if [[ -x "$(STT_BIN)" ]]; then \
		"$(STT_BIN)" daemon; \
	else \
		$(MAKE) -C scriber-client build >/dev/null && ./scriber-client/dist/stt daemon; \
	fi

doctor:
	@if [[ -x "$(STT_BIN)" ]]; then \
		"$(STT_BIN)" doctor; \
	else \
		$(MAKE) -C scriber-client build >/dev/null && ./scriber-client/dist/stt doctor; \
	fi

test:
	$(MAKE) -C scriber-client test
	cd scriber-server && python3 -m compileall -q scriber_server

clean:
	$(MAKE) -C scriber-client clean
