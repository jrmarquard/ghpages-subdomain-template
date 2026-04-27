# GitHub Pages Subdomain Template

A minimal, reusable repository template for publishing subdomains to GitHub Pages. It handles the CI/CD pipeline (automated deploys on push to `main`) and DNS validation (weekly check + on-demand). It is completely agnostic about how your static site is built — that is entirely your responsibility via a single file: `scripts/build.sh`.

---

## Prerequisites

- **GitHub account** — the repo must be **public** (GitHub Pages is free for public repos only)
- **`gh`** (GitHub CLI) — installed and authenticated (`gh auth login`)
- **`jq`** — for parsing `template.config.json` in scripts and workflows
- **`git`**
- **A domain with DNS access** — you will need to add two DNS records at your registrar or DNS provider
- **A static site build process of any kind** — the template imposes no constraints here

---

## Quickstart (humans)

**1. Create a repo from this template:**

Via GitHub UI: click **"Use this template"** → **"Create a new repository"**, then clone your new repo.

Via CLI:
```bash
gh repo create my-new-site --template jrmarquard/ghpages-subdomain-template --public --clone
cd my-new-site
```

**2. Edit two values in `template.config.json`:**

```json
{
  "subdomain": "blog.example.com",
  "build_output_dir": "dist"
}
```

Update `CNAME` to match `subdomain` exactly.

**3. Run setup:**

```bash
bash scripts/setup.sh
```

The script will initialize git (if needed), create the GitHub repo (if needed), enable Pages, and print the DNS records to add.

**4. Implement `scripts/build.sh`** — see [Build Contract](#build-contract).

**5. Add the DNS records** printed by setup at your registrar.

---

## Using This Template with an AI Agent

Agents should follow these steps in order. Pre-populating config files before running `setup.sh` avoids all interactive prompts.

### Step 1 — Get the template files

```bash
gh repo create my-new-site --template jrmarquard/ghpages-subdomain-template --public --clone
cd my-new-site
```

### Step 2 — Set config values

Edit `template.config.json`:
- Set `subdomain` to the target subdomain (e.g. `blog.example.com`)
- Set `build_output_dir` to the build tool's output directory (`dist`, `out`, `public`, `_site`, etc.)

Update `CNAME` to contain exactly the same subdomain value, with a trailing newline.

Do **not** set `github_owner` — `setup.sh` sets it automatically from the git remote.

### Step 3 — Implement `scripts/build.sh`

Replace the placeholder body with the actual build commands. Output must go to the directory specified by `build_output_dir`. See [Build Contract](#build-contract).

### Step 4 — Run setup

Since the repo was created via `--template`, the GitHub remote already exists and config files are pre-populated — `setup.sh` will run without any interactive prompts:

```bash
SETUP_YES=1 bash scripts/setup.sh
```

`SETUP_YES=1` auto-confirms the dirty-tree warning (expected because you just edited files). If the subdomain is still the placeholder value `subdomain.yourdomain.com`, the script will still prompt — ensure Step 2 is done first.

If creating the GitHub repo from scratch (no existing remote), also pass:

```bash
SETUP_REPO_NAME=my-new-site SETUP_REPO_DESC="optional description" SETUP_YES=1 bash scripts/setup.sh
```

### Step 5 — Push and deploy

```bash
git add -A && git commit -m "initial site" && git push
```

This triggers the deploy workflow. It will fail until `scripts/build.sh` is implemented — if Step 3 is done, the first push will deploy.

### Minimum prompt for an agent

> Use the template at `jrmarquard/ghpages-subdomain-template`. Set subdomain to `{subdomain}` and `build_output_dir` to `{dir}`. Implement `scripts/build.sh` to build using `{tooling}`. Run `SETUP_YES=1 bash scripts/setup.sh` to configure Pages. Do not modify any workflow files.

---

## Build Contract

The deploy workflow always runs `bash scripts/build.sh`. That file is the only thing you must implement. It can do anything — install dependencies, run any build tool, call any runtime. Output must be written to the directory specified by `build_output_dir` in `template.config.json`.

| Tool | `scripts/build.sh` body |
|---|---|
| Node / Vite / Astro | `npm ci && npm run build` |
| Hugo | `hugo --minify` |
| Jekyll | `bundle install && bundle exec jekyll build` |
| Python / MkDocs | `pip install -r requirements.txt && mkdocs build` |

---

## Configuration Reference

| File | Field | What to set |
|---|---|---|
| `template.config.json` | `subdomain` | Your actual subdomain (e.g. `blog.example.com`) |
| `template.config.json` | `build_output_dir` | Your build tool's output directory |
| `CNAME` | _(whole file)_ | Your actual subdomain — must match `template.config.json` exactly |

`github_owner` is set automatically by `setup.sh` — do not set it manually.

---

## Environment Variables for `setup.sh`

| Variable | Effect |
|---|---|
| `SETUP_YES=1` | Auto-confirms the dirty working tree warning |
| `SETUP_REPO_NAME=<name>` | Skips the repo name prompt (used when no remote exists yet) |
| `SETUP_REPO_DESC=<desc>` | Skips the repo description prompt (used with `SETUP_REPO_NAME`) |

---

## DNS Validation

Run at any time:
```bash
gh workflow run validate-dns.yml
```

Also runs automatically every Monday at 09:00 UTC. Each check prints a specific remediation hint on failure:

- **CNAME check** — verifies `{subdomain}` points to `{owner}.github.io`
- **TXT verification check** — verifies the GitHub Pages domain ownership TXT record
- **HTTP reachability check** — verifies the site responds with HTTP 2xx over HTTPS

---

## Branch Strategy

| Branch | Purpose |
|---|---|
| `main` | Source code — push here to trigger deploys |
| `gh-pages` | Auto-managed by the deploy workflow — never commit here manually |

---

## Conventions

| Convention | Value | Reason |
|---|---|---|
| Pages branch | `gh-pages` | Clean separation of source and output |
| Deploy action | `peaceiris/actions-gh-pages` (SHA-pinned) | Mature, handles CNAME correctly |
| Build entrypoint | `bash scripts/build.sh` | Runtime-agnostic; any language or tool can implement it |
| Config source of truth | `template.config.json` | Single file to update when adapting |
| CNAME source of truth | `CNAME` file in repo root | Required by GitHub Pages to persist custom domain across deploys |
| Repo visibility | Public | GitHub Pages is free for public repos only |

---

## Out of Scope

- How the static site is built
- Runtime or package manager installation (handle in `scripts/build.sh`)
- Site content, structure, or styling
- Environment variables needed by the build
- Preview/staging deployments
- DNS provider automation
