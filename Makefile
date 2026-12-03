.PHONY: help dev build preview install test lint-prose check check-links

# --- Toolchain selection ----------------------------------------------------
#
# npm runs directly when it is installed. Otherwise the build falls back to a
# container (podman or docker) so the project works without installing Node on
# the host. Override with `make dev USE_CONTAINER=1` to force the container, or
# `CONTAINER_RUNTIME=docker` to pick a runtime.
NPM_BIN := $(shell command -v npm 2>/dev/null)
# Prefer the real `podman` binary over a `docker` shim that wraps it.
CONTAINER_RUNTIME ?= $(shell command -v podman 2>/dev/null || command -v docker 2>/dev/null)
IMAGE := open-aviation-website-dev

ifndef USE_CONTAINER
ifeq ($(NPM_BIN),)
USE_CONTAINER := 1
endif
endif

ifdef USE_CONTAINER
ifeq ($(CONTAINER_RUNTIME),)
$(error npm is not installed and no container runtime (podman/docker) was found — install one of them)
endif

# A rootless runtime (rootless podman or rootless docker) maps the container's
# root to the host user, so bind-mounted files keep the right ownership; running
# as the host uid there would map to an unprivileged subordinate uid that cannot
# write to the repo. Rootful docker does not remap, so run as the host user
# there to avoid root-owned files in the working tree.
ifeq ($(findstring podman,$(CONTAINER_RUNTIME)),)
ifeq ($(findstring rootless,$(shell $(CONTAINER_RUNTIME) info --format '{{.SecurityOptions}}' 2>/dev/null)),)
CONTAINER_USER := --user $(shell id -u):$(shell id -g) -e HOME=/tmp -e npm_config_cache=/tmp/.npm
endif
endif

# Attach a TTY only when one is present (keeps `make build` working in CI).
TTY := $(shell [ -t 0 ] && echo -it)
CONTAINER_RUN := $(CONTAINER_RUNTIME) run --rm $(TTY) -v $(CURDIR):/app $(CONTAINER_USER) -e ASTRO_HOST=1
NPM := $(CONTAINER_RUN) $(IMAGE) npm
VALE := $(CONTAINER_RUN) $(IMAGE) vale
LYCHEE := $(CONTAINER_RUN) $(IMAGE) lychee
# Absolute path lychee resolves root-relative links (/contact/) against. Inside
# the container the repo is bind-mounted at /app.
DIST_ROOT := /app/dist
# Stamp file marking the last successful image build, so plain `make` runs only
# rebuild the image when the Dockerfile is newer (no runtime call otherwise).
IMAGE_STAMP := .image.stamp
else
NPM := npm
VALE := vale
LYCHEE := lychee
DIST_ROOT := $(CURDIR)/dist
endif

help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "%-12s %s\n", $$1, $$2}'

ifdef USE_CONTAINER
# Rebuild the image whenever the Dockerfile changes; `make` skips it otherwise
# because the stamp is newer. `touch Dockerfile` (or delete the stamp) forces a
# rebuild. A bind-mount image has no COPY steps, so the Dockerfile is its only input.
$(IMAGE_STAMP): Dockerfile
	$(CONTAINER_RUNTIME) build -t $(IMAGE) .
	@touch $@
endif

# npm writes node_modules/.package-lock.json on every successful install, so it
# is a reliable marker: a missing, emptied or half-installed node_modules has
# no such file (or an old one), which triggers a fresh install.
NODE_MODULES := node_modules/.package-lock.json

$(NODE_MODULES): $(IMAGE_STAMP) package.json package-lock.json
	$(NPM) install
	@touch $@

install: $(NODE_MODULES) ## Install dependencies

dev: $(NODE_MODULES) ## Start dev server at localhost:4321
ifdef USE_CONTAINER
	$(CONTAINER_RUN) -p 4321:4321 $(IMAGE) npm run dev
else
	npm run dev
endif

build: $(NODE_MODULES) ## Build site to ./dist/
	$(NPM) run build

preview: build ## Preview the built site locally
ifdef USE_CONTAINER
	$(CONTAINER_RUN) -p 4321:4321 $(IMAGE) npm run preview
else
	npm run preview
endif

test: $(NODE_MODULES) ## Run e2e tests (CI uses the Playwright image; locally needs Chromium: npx playwright install --with-deps chromium)
	$(NPM) test

lint-prose: $(IMAGE_STAMP) ## Spell- and style-check content with Vale
	$(VALE) src/content/docs/

check: lint-prose build ## Run all fast checks (prose + internal link validation)

check-links: build ## Check internal AND external links over the network (lychee)
	$(LYCHEE) --root-dir $(DIST_ROOT) './dist/**/*.html'
