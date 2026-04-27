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

## Getting the Template Files

**Via GitHub UI:** click **"Use this template"** → **"Create a new repository"**, then clone your new repo.

**Via CLI:**
```bash
gh repo create my-new-site --template <owner>/ghpages-subdomain-template --public --clone
cd my-new-site
```

**Manually (for agents or advanced use):** copy the template files into any directory. `setup.sh` will initialize git and create the GitHub repo for you.

---

## Setup

Navigate to your project directory and run:

```bash
bash scripts/setup.sh
```

The script will:
- Initialize a git repo if one does not exist
- Create and push a GitHub repo if one does not exist (prompts for name, defaults to current directory name)
- Configure the subdomain and GitHub owner
- Enable GitHub Pages and set the custom domain
- Print the exact DNS records to add at your registrar

The only things left after running it:
1. Add the DNS records at your registrar/DNS provider
2. Implement `scripts/build.sh`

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

## Configuration

Only these values need updating when adapting the template:

| File | Field | What to set |
|---|---|---|
| `template.config.json` | `subdomain` | Your actual subdomain (e.g. `blog.example.com`) |
| `template.config.json` | `build_output_dir` | Your build tool's output directory (`dist`, `out`, `public`, `_site`, etc.) |
| `CNAME` | _(whole file)_ | Your actual subdomain — must match `template.config.json` exactly |

`github_owner` is set automatically by `setup.sh` from the git remote — do not set it manually.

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

## Using This Template with an AI Agent

Minimum instructions to give an agent:

> Use the ghpages-subdomain-template as the base. Set subdomain to `{subdomain}`. Set `build_output_dir` to `{dir}`. Implement `scripts/build.sh` to build the site using `{tooling}`. Run `bash scripts/setup.sh` to initialize git, create the GitHub repo, and configure Pages.

The agent does not need to touch any workflow files, DNS validation logic, or deployment configuration.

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
