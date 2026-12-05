VERSION := $(shell grep -m1 '^version=' module/module.prop | cut -d= -f2- | tr -d '\r')
MOD_ID  := $(shell grep -m1 '^id=' module/module.prop | cut -d= -f2- | tr -d '\r')
ZIP_OUT := dist/SkiaVK-$(VERSION).zip

.PHONY: all webui lint validate zip clean

all: zip

webui:
	cd webui && bun install --frozen-lockfile && bun run build

lint:
	shellcheck -s sh -e SC1091,SC2034,SC2154 module/*.sh module/scripts/*.sh
	bun /home/kodyy/Projects/.agents/skills/taste-skill/scripts/lint.mjs webui/src --app

validate:
	bash /home/kodyy/Projects/.agents/skills/module-creator/scripts/validate.sh module

zip: webui
	mkdir -p dist
	rm -f $(ZIP_OUT)
	cd module && zip -r -9 ../$(ZIP_OUT) . -x '*.git*' '.DS_Store' '__MACOSX/*' 'update.json'
	bash /home/kodyy/Projects/.agents/skills/module-creator/scripts/validate.sh $(ZIP_OUT)

clean:
	rm -rf dist module/webroot .taste-skill
