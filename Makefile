# ==================================================================================== #
# POHJOLA FRAMEWORK — PureScript + Solid (purs-solid) + Tailwind CSS
# ==================================================================================== #

# Paths
#   dist/        — PUBLIC static root ONLY (css, assets, images, favicon).
#                  The server bundle must never live here or it gets served.
#   dist-server/ — bundled server.js (private, never under the static root)
DIST_DIR ?= dist
SERVER_BUNDLE_DIR ?= dist-server
STATIC_EXPORT_DIR ?= dist-static
IMAGE_NAME ?= localhost/pohjola-framework:latest

# Local-dev origin default. The Origin gate (App.Main.sameOriginOk) requires
# POSTs to match BASE_URL exactly — without this, forms 404 against the prod
# default https://example.com. `make dev` and `make run` rebind via
# scripts/pick-port.js (3000–3099) and set BASE_URL to the bound port.
export BASE_URL ?= http://localhost:3000

# spago bundle shells out to esbuild (devDependency, installed locally)
export PATH := $(CURDIR)/node_modules/.bin:$(PATH)

BUN := $(shell command -v bun 2>/dev/null || echo $(HOME)/.bun/bin/bun)
SPAGO := $(BUN) x spago

.PHONY: all help deps assets assets-check daisy-includes client optimize-images dev watch css css-watch bundle build sync-static run test test/integration test/integration/down test/e2e verify check deploy image up down clean gate generator-policy design-policy fast local full ci-equivalent format format-check gen-sql export-static new-feature evals eval

# ==================================================================================== #
# HELPERS
# ==================================================================================== #

## all: build + test — the full local check
.PHONY: all
all: check

## help: print this help message
.PHONY: help
help:
	@echo 'Usage:'
	@sed -n 's/^##//p' ${MAKEFILE_LIST} | column -t -s ':' | sed -e 's/^/ /'

# Paths
.PHONY: format
format:
	$(BUN) x purs-tidy format-in-place 'src/**/*.purs' 'test/**/*.purs'

## format-check: verify formatting (runs in make check + CI)
.PHONY: format-check
format-check:
	$(BUN) x purs-tidy check 'src/**/*.purs' 'test/**/*.purs'

## gate: structural policy checks (Policy.Contract via Test.Gate)
.PHONY: gate
gate:
	$(SPAGO) build --pure
	$(BUN) -e "import { main } from './output/Test.Gate/index.js'; main()"

## generator-policy: validate the canonical generator and App.Ui boundary
.PHONY: generator-policy design-policy
generator-policy:
	@$(BUN) scripts/verify-generator-fixture.js
	@$(BUN) scripts/verify-bun-ffi-surface.js
	@$(BUN) scripts/gen-ui-coverage.js --check
	@$(BUN) scripts/verify-e2e-page-attrs.js

## audit: dependency vulnerability scan (informational — see target for why it does not gate)
.PHONY: audit
audit:
	@echo "bun audit: reports known advisories in installed packages. Non-blocking:"
	@echo "current advisories are all transitive dev-tooling (spago-installer via"
	@echo "tar, playwright cert verification) with no upstream fix or pin available"
	@echo "yet, and none appear in a shipped runtime dependency (package.json"
	@echo "dependencies is empty). Read the output; do not ignore a new advisory"
	@echo "landing in a package this repo actually ships."
	@$(BUN) audit || true

## design-policy needs the sheet to compile, and the sheet imports the
## generated css/daisy.css — so it regenerates it rather than requiring a prior
## `make css` (a clean checkout has no css/daisy.css at all).
design-policy: generator-policy daisy-includes
	@$(BUN) scripts/verify-theme.js

# ==================================================================================== #
# DEPENDENCIES
# ==================================================================================== #

## deps: install PureScript dependencies + Bun packages + vendor submodules
.PHONY: deps
deps:
	git submodule update --init --depth 1 vendor/daisyui
	$(BUN) install
	$(SPAGO) install

# ==================================================================================== #
# STATIC ASSETS
# ==================================================================================== #

ASSETS_DIR := static/assets/js

## assets: build the first-party browser assets
##
## There is nothing to download any more (ADR-017): after Datastar and Splide
## were retired, the only script under `static/assets/js` is `client.js`,
## compiled from this repo's own PureScript. CI calls `make assets`; this target
## is what it should have found.
.PHONY: assets
assets: client
	@echo "Browser assets built from src/App/Browser — no vendored runtime to fetch."

## assets-check: prove every script the server can serve is first-party (ADR-017)
##
## There is nothing to download and nothing to hash: after Datastar and Splide
## were retired, the only script under `static/assets/js` is `client.js`, which
## is compiled from this repo's own PureScript. The check is therefore that the
## directory holds exactly that file and that the document references no other
## script transport.
.PHONY: assets-check
assets-check:
	@echo "Checking every script the server can serve is first-party..."
	@$(BUN) scripts/check-assets.js

## optimize-images: AVIF/WebP siblings next to static/images/stay/*.jpg (sharp)
.PHONY: optimize-images
optimize-images:
	$(BUN) scripts/optimize-images.js

# ==================================================================================== #
# DEVELOPMENT
# ==================================================================================== #

## dev: one supervisor — bind-loop port, CSS file, live-reload, Spago on .purs
.PHONY: dev
dev:
	@$(BUN) scripts/dev.js

## watch: same watchers as make dev, no server
.PHONY: watch
watch:
	@$(BUN) scripts/dev.js --no-server

## daisy-includes: regenerate css/daisy.css from scripts/lib/daisy-include.js
##
## `css/daisy.css` is generated, not authored — Daisy 5 does not tree-shake its
## components, so the include list *is* the shake, and committing the output
## would let it drift from the list (ADR-018). Every path that compiles the
## sheet therefore depends on this target rather than assuming the file exists.
.PHONY: daisy-includes
daisy-includes:
	@$(BUN) scripts/write-daisy-includes.js

## css: compile the one stylesheet and inline it
.PHONY: css
css: daisy-includes
	mkdir -p $(DIST_DIR)/css
	$(BUN) scripts/embed-css.js

## css-watch: Tailwind file watch (no embed — make dev uses this path)
.PHONY: css-watch
css-watch: daisy-includes
	mkdir -p $(DIST_DIR)/css
	$(BUN) x @tailwindcss/cli -i css/input.css -o $(DIST_DIR)/css/styles.css --watch

# ==================================================================================== #
# BUILD
# ==================================================================================== #

## client: bundle the browser entry (App.Browser.Entry) into static/assets/js
.PHONY: client
client:
	$(SPAGO) build --pure
	@# The ui-sdk trees are generated, not compiled: `spago build` leaves
	@# `output/App.Ui.Sdk.Generated/` missing on a cleaned tree, and both bundles
	@# import it. Same ordering reason as the `vog` fork (ADR-026).
	$(BUN) scripts/build-ui-sdk.js
	$(BUN) scripts/build-client.js
	$(BUN) scripts/write-client-asset.js
	$(SPAGO) build --pure

## bundle: bundle PureScript server to dist-server/ (NEVER into dist/ —
## dist is the public static root; a bundle there would be served by /server.js)
.PHONY: bundle
bundle:
	mkdir -p $(SERVER_BUNDLE_DIR) $(DIST_DIR)/css $(DIST_DIR)/images
	$(SPAGO) bundle --module App.Main --outfile $(SERVER_BUNDLE_DIR)/server.js --bundle-type app --platform node --pure --strict

## build: production build (derived stills + bundle JS + Tailwind + static assets)
.PHONY: build
build: optimize-images css client bundle
	@$(MAKE) sync-static

## sync-static: make $(DIST_DIR) mirror static/ exactly
##
## `cp -r` merges: it overwrites files that exist and leaves files that no
## longer exist in `static/` sitting in `dist/` forever. That is how
## `dist/assets/js/datastar.js` kept being served after ADR-017 deleted it, and
## how a retired Splide selector survived in the inlined stylesheet. The
## destination is a *mirror*, so it is replaced, not updated.
.PHONY: sync-static
sync-static:
	rm -rf $(DIST_DIR)/assets $(DIST_DIR)/images $(DIST_DIR)/fonts
	cp -R static/assets static/images static/fonts $(DIST_DIR)/ 2>/dev/null || true
	cp static/favicon.svg $(DIST_DIR)/ 2>/dev/null || true

# ==================================================================================== #
# RUN
# ==================================================================================== #

## run: production bundle + local server (same CSS pipeline as deploy)
.PHONY: run
run: build
	@eval $$($(BUN) scripts/pick-port.js --export) && echo "[pohjola] Running at $$BASE_URL" && $(BUN) $(SERVER_BUNDLE_DIR)/server.js

## migrate: run pending database migrations (requires DATABASE_URL)
## Bundles with MIGRATE_ONLY=1 so the server exits after migrating.
.PHONY: migrate
migrate: bundle
	DATABASE_URL=$${DATABASE_URL:-postgres://postgres:postgres@localhost:5432/app} \
	MIGRATE_ONLY=1 $(BUN) $(SERVER_BUNDLE_DIR)/server.js

## migrate-create: create a new empty migration file (usage: make migrate-create NAME=create_users)
.PHONY: migrate-create
migrate-create:
	@test -n "$(NAME)" || { echo "Usage: make migrate-create NAME=create_users"; exit 1; }
	@next=$$(ls migrations/*.sql 2>/dev/null | wc -l | tr -d ' ') && \
		num=$$(printf '%03d' $$((next + 1))) && \
		file="migrations/$${num}_$(NAME).sql" && \
		printf '-- Migration: %s\n-- Add your SQL here (multi-statement OK, no parameters)\n\n' "$$NAME" > $$file && \
		echo "Created $$file"

# ==================================================================================== #
# TESTING
# ==================================================================================== #

## test: run PureScript unit + property tests under Bun (production runtime)
.PHONY: test
test:
	$(SPAGO) build --pure
	@# Same reason as `make client`: the ui-sdk trees are generated, so a cleaned
	@# tree has no `output/App.Ui.Sdk.Generated/` and the suite fails to import.
	$(BUN) scripts/build-ui-sdk.js
	$(BUN) -e "import { main } from './output/Test.Main/index.js'; main()"
	$(BUN) test scripts/pick-port.test.js scripts/carousel-settle.test.js

## test/integration: run Venom HTTP tests via Docker Compose
.PHONY: test/integration
test/integration:
	docker compose -f docker-compose.test.yml up --build --abort-on-container-exit --exit-code-from venom

## test/integration/down: tear down integration test containers
.PHONY: test/integration/down
test/integration/down:
	docker compose -f docker-compose.test.yml down -v

## test/e2e: run Playwright browser tests (spawns its own server on a free port;
## set E2E_USE_RUNNING=1 BASE_URL=… to measure one that is already running)
.PHONY: test/e2e
test/e2e:
	$(BUN) x playwright test

## verify: serve on a proven origin and measure the ADR-017 claims in real Chrome
.PHONY: verify
verify: build
	$(BUN) scripts/verify-origin.mjs

## check: full pre-push validation (build + test — mirrors CI)
.PHONY: check
check: full
	@echo "All checks passed."

## fast: cheap local policy and formatting checks
fast: gate format-check

## local: fast checks plus the normal local build
local: fast build

## full: complete local validation (build, tests, assets, formatting)
full: gate design-policy build test assets-check format-check

## ci-equivalent: canonical CI validation target (excluding integration/e2e jobs)
ci-equivalent: full

# ==================================================================================== #
# SCAFFOLDING
# ==================================================================================== #

## new-feature: scaffold a feature (usage: make new-feature NAME=Team [TYPE=data] [SLUG_FR=equipe] [WIRE=1] [CHROME=1])
.PHONY: new-feature
new-feature:
	@$(BUN) scripts/auto-scaffold.js --name=$(NAME) $(if $(TYPE),--type=$(TYPE),) $(if $(SLUG_EN),--slug-en=$(SLUG_EN),) $(if $(SLUG_FR),--slug-fr=$(SLUG_FR),) $(if $(WIRE),--wire,) $(if $(CHROME),--chrome,)

## ui-coverage: regenerate App.Ui ↔ DaisyUI coverage map
.PHONY: ui-coverage
ui-coverage:
	@$(BUN) scripts/gen-ui-coverage.js

## new-ui-primitive: scaffold an App.Ui primitive (usage: make new-ui-primitive NAME=Accordion [VENDOR=accordion])
.PHONY: new-ui-primitive
new-ui-primitive:
	@$(BUN) scripts/new-ui-primitive.js --name=$(NAME) $(if $(VENDOR),--vendor=$(VENDOR),)

## gen-sql: generate PureScript types & codecs from SQL migrations (usage: make gen-sql [FILE=migrations/001.sql] [TABLE=comments] [OUT=path])
.PHONY: gen-sql
gen-sql:
	@$(SPAGO) build --quiet && $(BUN) --eval "import('./output/App.Cli.GenSql/index.js').then(m => m.main())" -- $${FILE:+"--file=$(FILE)"} $${TABLE:+"--table=$(TABLE)"} $${OUT:+"--out=$(OUT)"}

## export-static: prerender static routes to plain HTML for a serverless host
## like GitHub Pages (usage: make export-static [PAGES_URL=https://user.github.io/repo] [DOMAIN=example.com] [OUT=dist-static])
## Every internal link is root-relative -- a project site with no custom
## domain (https://user.github.io/repo-name/) will 404 on every link. Set
## DOMAIN to write the CNAME file GitHub Pages expects, or use a
## <user>.github.io root repo instead; either serves from the domain root.
## (PAGES_URL, not BASE_URL: that name is already this Makefile's dev/prod
## server origin, exported with its own default -- reusing it here would
## silently shadow this target's own default with the dev server's.)
.PHONY: export-static
export-static: css client
	rm -rf $(if $(OUT),$(OUT),$(STATIC_EXPORT_DIR))
	$(SPAGO) build --quiet
	$(BUN) --eval "import('./output/App.Cli.ExportStatic/index.js').then(m => m.main())" -- $${PAGES_URL:+"--base-url=$(PAGES_URL)"} $${DOMAIN:+"--domain=$(DOMAIN)"} $${OUT:+"--out=$(OUT)"}
	@mkdir -p $(if $(OUT),$(OUT),$(STATIC_EXPORT_DIR))
	@cp -R static/assets static/images $(if $(OUT),$(OUT),$(STATIC_EXPORT_DIR))/ 2>/dev/null || true
	@cp static/favicon.svg $(if $(OUT),$(OUT),$(STATIC_EXPORT_DIR))/ 2>/dev/null || true

# ==================================================================================== #
# AGENT EVALS
# ==================================================================================== #

## evals: list available agent evals
.PHONY: evals
evals:
	@$(BUN) evals/run-eval.js

## eval: show prompt (EVAL=01-add-page) or run checks (CHECK=1)
.PHONY: eval
eval:
ifndef EVAL
	@echo 'Usage: make eval EVAL=01-add-page'
	@echo '       make eval EVAL=01-add-page CHECK=1'
	@exit 2
endif
	@$(BUN) evals/run-eval.js $(EVAL) $(if $(CHECK),--check,)

## eval-repo-law: evals that must pass on a clean master (not 01/02/03)
.PHONY: eval-repo-law
eval-repo-law:
	$(MAKE) eval EVAL=04-add-ffi CHECK=1
	$(MAKE) eval EVAL=05-add-auth CHECK=1
	$(MAKE) eval EVAL=08-browser-interactivity CHECK=1
	$(MAKE) eval EVAL=09-script-security CHECK=1
	$(MAKE) eval EVAL=12-add-ui-component CHECK=1

# ==================================================================================== #
# DOCKER
# ==================================================================================== #

## image: build Docker image
.PHONY: image
image: build
	docker build -t $(IMAGE_NAME) .

## up: start production stack via Docker Compose
.PHONY: up
up:
	docker compose up -d --build

## down: stop production stack
.PHONY: down
down:
	docker compose down

# ==================================================================================== #
# DEPLOY (homelab quadlet)
# ==================================================================================== #
#
# Auto-deploy on push: homelab poll timer runs rebuild-if-changed every 2 min.
# Manual deploy: make deploy (rebuild image + restart container + reload Caddy).
#
# Prerequisites (one-time):
#   1. ~/projects/homelab cloned alongside this repo
#   2. cd ~/projects/homelab && ./podman/scripts/install.sh

SERVICE := pohjola-framework

## deploy: check + rebuild image + restart container + reload Caddy + verify
.PHONY: deploy
deploy: check
	@echo "==> Rebuilding image via quadlet build unit..."
	systemctl --user restart $(SERVICE)-build.service
	@echo "==> Restarting container..."
	systemctl --user restart $(SERVICE).service
	@echo "==> Reloading Caddy..."
	systemctl --user restart caddy.service
	@echo "==> Verifying..."
	@sleep 3
	@curl -sf -o /dev/null -w "  healthz:  %{http_code}\n" http://127.0.0.1:3003/healthz \
		|| (echo "  healthz: FAILED" && exit 1)
	@curl -sf -o /dev/null -w "  public:  %{http_code}\n" https://pohjola.icaro.fr/healthz \
		|| (echo "  public:  FAILED (may need a few seconds for Caddy)" && exit 1)
	@echo ""
	@echo "Deployed. Status: systemctl --user status $(SERVICE).service"

# ==================================================================================== #
# CLEAN
# ==================================================================================== #

## clean: remove build artifacts
.PHONY: clean
clean:
	rm -rf $(DIST_DIR) $(SERVER_BUNDLE_DIR) $(STATIC_EXPORT_DIR) output output-es .spago
