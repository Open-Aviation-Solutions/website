# Open Aviation Solutions website

Source for [openaviation.solutions](https://openaviation.solutions) — a docs site for Australian flight training resources. Built with [Astro](https://astro.build) + [Starlight](https://starlight.astro.build), deployed to GitHub Pages on push to `main`.

## Commands

```
make install      # install deps
make dev          # dev server at localhost:4321
make build        # build to ./dist/
make preview      # preview the built site locally
make test         # run Playwright e2e tests (CI only — see memory)
make lint-prose   # spell- and style-check content with Vale
make check        # fast checks: prose + build (build validates internal links)
make check-links  # build, then check internal AND external links (lychee, network)
```

Prose linting uses [Vale](https://vale.sh) with the `en_AU` Hunspell dictionary
and a custom aviation vocabulary at `.vale/styles/config/vocabularies/Aviation/accept.txt`.
Add new domain terms (acronyms, aircraft types, proper names) there rather than
disabling rules. The same setup runs in CI on every push and PR.

### Link checking

Links are checked in two complementary ways:

- **Internal links** are validated at build time by the
  [`starlight-links-validator`](https://github.com/HiDeoo/starlight-links-validator)
  plugin (configured in `astro.config.mjs`). A broken in-site link or missing
  heading anchor fails `make build`, so it also fails `make check` and the CI
  `check` job on every push and PR. This is fast and deterministic — no network.
- **External links** (plus internal, for completeness) are checked by
  [lychee](https://lychee.cli.rs) over the built `./dist` HTML via
  `make check-links`. Because external links break for reasons outside this repo
  and the network is flaky, this does *not* run on push/PR. CI runs it on a
  weekly schedule and on demand (`.github/workflows/link-check.yml`,
  `workflow_dispatch`); GitHub notifies the repo owner if a scheduled run fails.

lychee's behaviour (retries, timeouts, accepted status codes, and known
false-positive URLs such as LinkedIn's HTTP 999 bot block and the 404 page's
self-canonical) is configured in `lychee.toml`. Add new false positives there
rather than disabling the check.

### Running without a local Node toolchain

`make dev`, `make build` and `make check` work whether or not Node is installed
on the host:

- If `npm` is on `PATH`, the Make targets run it directly.
- If not, they fall back to a container built from `Dockerfile` (Node 24 plus
  the Vale prose linter and the en_AU Hunspell dictionary `make check` needs,
  and the lychee link checker `make check-links` needs). The image is built
  automatically on first use. Either `podman` or `docker` is detected; override
  with `CONTAINER_RUNTIME=docker` or force the container path with
  `make dev USE_CONTAINER=1`.

The Vale version baked into the image (`VALE_VERSION` ARG in `Dockerfile`) is
kept in sync with the `VALE_VERSION` env var in `.github/workflows/ci.yml`,
which is how CI installs Vale on the runner directly. Likewise the
`LYCHEE_VERSION` ARG in `Dockerfile` is kept in sync with the `LYCHEE_VERSION`
env var in `.github/workflows/link-check.yml`.

The container bind-mounts the repo (so edits and `node_modules` live on the
host as usual) and forwards the Astro dev/preview server on port **4321**
(the Makefile sets `ASTRO_HOST=1` so `astro.config.mjs` binds it to all
interfaces). A rootless runtime (rootless podman or rootless docker, detected
via `info`) keeps host file ownership automatically; under rootful docker the
container runs as the host user for the same reason. Passing `--user` to a
rootless runtime would break this, mapping to an unprivileged subordinate uid
that cannot write to the repo. Dependencies reinstall whenever
`node_modules/.package-lock.json` is missing or older than `package.json` /
`package-lock.json`, so deleting `node_modules` is enough to force a reinstall. The
image rebuilds automatically when the `Dockerfile` changes (tracked via a
`.image.stamp` file); `touch Dockerfile` forces a rebuild.

The image has no browser, so `make test` (Playwright) still needs a host Node
toolchain with browsers installed, or the Playwright container CI uses.

## Architecture

All content lives in `src/content/docs/` as `.mdx` files. Each file maps directly to a URL route — Starlight handles the layout, sidebar, and navigation automatically.

- `src/content/docs/index.mdx` — homepage (uses `template: splash`)
- `src/components/` — Astro layout components (header, footer, hero, info cards)
- `src/content/docs/open-aviation-components.mdx` — overview of the interactive learning components; per-component documentation lives on the [components docs site](https://open-aviation-solutions.github.io/open-aviation-components/)
- `src/assets/` — images referenced from MDX content (Astro optimises these at build time)
- `public/` — static files served verbatim (includes `CNAME` for the custom domain)

The sidebar is defined manually in `astro.config.mjs` — adding a new page requires adding an entry there too.

The interactive learning components themselves are not embedded on this site. The website shows screenshots that link out to the [components docs site](https://open-aviation-solutions.github.io/open-aviation-components/), which carries both the non-technical guidance and the technical embedding reference for each component. This keeps the website free of the `@open-aviation-solutions/components` and `three` dependencies and avoids two sources of truth per component.

### Pages the apps link to

The Pilot Logbook pages in `src/content/docs/open-aviation-software/pilot-logbook/`
and the Pilot Logbook app's onboarding flow change together: when one changes,
check the other. `quickstart.mdx` gets you started, `syncing.mdx` connects
GitHub, and `troubleshooting.mdx` covers what goes wrong while connecting.

The app links to the quickstart's root and to its
`#add-the-pilot-logbook-github-integration`. Profile's Account links to the
quickstart's root too, as **How to set up GitHub for your logbook**, though the
GitHub steps are on the syncing page: the quickstart's "Already using the app?"
note points there. That link should open the syncing page instead, once
pilot-logbook changes it; the note can go then. That step is on the syncing page,
so the quickstart keeps a short section with that heading which points to it:
don't rename or remove it. Starlight can't redirect an anchor, because the
part of a URL after `#` never reaches the server. Keep the syncing and
troubleshooting pages' headings too (`#create-a-github-account`,
`#create-your-logbook-repository`, `#add-the-pilot-logbook-github-integration`,
`#connect-github-in-the-app`, `#sign-in-to-the-logbook`, and each problem on the
troubleshooting page), since the pages link to each other by them.

Starlight makes a heading's id from its text, so renaming a heading changes its
anchor. MDX rejects a custom `{#id}` after a heading, and a raw `<h2 id="…">`
gets no anchor link or "On this page" entry, so the heading text is the only way
to set the id.

## Voice and transparency

This site represents a one-person operation. Use "I" rather than "we" when referring to the company or its work — transparency about the solo nature of the project is core to the ethos. "We" is fine when referring to the broader community of pilots or learners (e.g. "we all want safer skies").

Do not append Unicode arrows (→, ➜, etc.) to link text. Plain link text is sufficient; the underline already signals the link.

## Images

Use only images this project owns or that are openly licensed for commercial
use: screenshots of Open Aviation Solutions' own apps, components and
briefings, or the owner's own photos.

Don't use screenshots of commercial flight simulators. This site belongs to a
business (the footer carries its trading name and ABN), so it counts as
commercial use:

- **Microsoft Flight Simulator**: Microsoft's
  [Game Content Usage Rules](https://www.xbox.com/en-US/developers/rules)
  allow screenshots only for personal, non-commercial use. They say that using
  game content to promote "a commercial venture (even just a commercial
  website)" needs Microsoft's permission, which it has not given anyone. Most
  aircraft and liveries are also third-party add-ons, which those rules can't
  license.
- **X-Plane**: the licence forbids distributing its artwork without Laminar
  Research's permission, and there is no current official screenshot policy.

A simulator showing incidentally on a screen in the owner's own photo of a
setup is a different matter from publishing a screenshot of it.

Homepage card images live in `src/assets/home/` and are shown as a band across
the top of each card (`src/components/FeatureCard.astro`, a 2.9:1 shape that
fades out towards the bottom). Crop each image so its interesting part sits in
the upper half, and provide it at least 1200px wide so it stays sharp on
high-density screens.

## Commit style

Do not add `Co-Authored-By` trailers. The developer is solely responsible for authorship of all commits, regardless of tooling used.

## Deployment

Pushes to `main` automatically build and deploy via `.github/workflows/deploy.yml` using `withastro/action` and `actions/deploy-pages`. The `public/CNAME` file and apex DNS settings pin the custom domain `openaviation.solutions`.
