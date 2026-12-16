VERSION       := $(shell grep -m1 '^version=' module/module.prop | cut -d= -f2- | tr -d '\r')
MOD_ID        := $(shell grep -m1 '^id=' module/module.prop | cut -d= -f2- | tr -d '\r')
ZIP_OUT       := dist/SkiaVK-$(VERSION).zip
SKILLS_DIR    ?= ../.agents/skills
VALIDATE_SH   ?= $(SKILLS_DIR)/module-creator/scripts/validate.sh
TASTE_LINT_JS ?= $(SKILLS_DIR)/taste-skill/scripts/lint.mjs

.PHONY: all webui lint validate zip clean

all: zip

webui:
	cd webui && bun install --frozen-lockfile && bun run build

lint:
	shellcheck -s sh -e SC1091,SC2034,SC2154 module/*.sh module/scripts/*.sh
	@if [ -f "$(TASTE_LINT_JS)" ]; then bun "$(TASTE_LINT_JS)" webui/src --app; else echo "skip: taste-skill linter not found"; fi

validate:
	@if [ -f "$(VALIDATE_SH)" ]; then bash "$(VALIDATE_SH)" module; else echo "skip: module-creator validate.sh not found"; fi

zip: webui
	mkdir -p dist
	rm -f $(ZIP_OUT)
	cd module && zip -r -9 ../$(ZIP_OUT) . -x '*.git*' '.DS_Store' '__MACOSX/*' 'update.json'
	@if [ -f "$(VALIDATE_SH)" ]; then bash "$(VALIDATE_SH)" "$(ZIP_OUT)"; fi

clean:
	rm -rf dist module/webroot .taste-skill
