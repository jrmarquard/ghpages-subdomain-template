#!/usr/bin/env bash
set -euo pipefail

# ─────────────────────────────────────────────
#  GitHub Pages subdomain template — setup.sh
#  Safe to run more than once (idempotent).
# ─────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

CONFIG_FILE="${REPO_ROOT}/template.config.json"
CNAME_FILE="${REPO_ROOT}/CNAME"

# ── Tracking for summary ────────────────────────────────────────────
GIT_INITIALIZED=false
REPO_CREATED=false
SUBDOMAIN_CONFIGURED=false
OWNER_SET=false
PAGES_BRANCH_READY=false
PAGES_ENABLED=false
DOMAIN_SET=false
HTTPS_STATUS="pending — enable in Settings → Pages once cert is issued"

# ── Step 0: Check hard dependencies ────────────────────────────────

check_deps() {
  local missing=false

  if ! command -v git &>/dev/null; then
    echo "ERROR: git is not installed."
    echo "  Install: https://git-scm.com/downloads"
    missing=true
  fi

  if ! command -v jq &>/dev/null; then
    echo "ERROR: jq is not installed."
    echo "  macOS:  brew install jq"
    echo "  Ubuntu: apt-get install jq"
    missing=true
  fi

  if ! command -v gh &>/dev/null; then
    echo "ERROR: gh (GitHub CLI) is not installed."
    echo "  Install: https://cli.github.com"
    missing=true
  fi

  if [ "$missing" = true ]; then
    exit 1
  fi

  if ! gh auth status &>/dev/null; then
    echo "ERROR: gh is not authenticated. Run: gh auth login"
    exit 1
  fi
}

# ── Step 1: Initialize git repo if needed ──────────────────────────

init_git() {
  cd "${REPO_ROOT}"

  if git rev-parse --git-dir &>/dev/null 2>&1; then
    echo "→ Git repo already exists, skipping init."
    return
  fi

  echo "→ Initializing git repository..."
  git init -b main
  git add -A
  git commit -m "chore: initial commit from template"
  GIT_INITIALIZED=true
  echo "  ✅ Git repo initialized."
}

# ── Step 2: Create GitHub repo if needed ───────────────────────────

create_github_repo() {
  cd "${REPO_ROOT}"

  if git remote get-url origin &>/dev/null 2>&1; then
    echo "→ Remote 'origin' already exists, skipping repo creation."
    return
  fi

  local default_name
  default_name="$(basename "${REPO_ROOT}")"

  if [ -n "${SETUP_REPO_NAME:-}" ]; then
    REPO_NAME="${SETUP_REPO_NAME}"
    REPO_DESC="${SETUP_REPO_DESC:-}"
    echo "→ Using SETUP_REPO_NAME=${REPO_NAME}"
  else
    echo ""
    read -rp "GitHub repo name [${default_name}]: " REPO_NAME
    REPO_NAME="${REPO_NAME:-${default_name}}"
    read -rp "Repository description (optional): " REPO_DESC
  fi

  echo "→ Creating GitHub repo '${REPO_NAME}'..."
  gh repo create "${REPO_NAME}" \
    --public \
    --description "${REPO_DESC}" \
    --source=. \
    --remote=origin \
    --push
  REPO_CREATED=true
  echo "  ✅ GitHub repo created and pushed."
}

# ── Step 3: Validate working tree ──────────────────────────────────

check_working_tree() {
  cd "${REPO_ROOT}"

  local status
  status=$(git status --porcelain)

  if [ -n "$status" ]; then
    echo ""
    echo "WARNING: There are uncommitted changes in your working tree:"
    echo "$status"
    echo ""
    echo "setup.sh will commit changes to CNAME and template.config.json."
    echo "A dirty tree risks bundling unintended changes."
    if [ "${SETUP_YES:-}" = "1" ]; then
      echo "→ SETUP_YES=1 set, continuing automatically."
    else
      read -rp "Continue anyway? [y/N]: " CONFIRM
      if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
        echo "Aborted."
        exit 1
      fi
    fi
  else
    echo "→ Working tree is clean."
  fi
}

# ── Step 4: Read and reconcile config ──────────────────────────────

reconcile_config() {
  cd "${REPO_ROOT}"

  local config_subdomain cname_value remote_url owner

  config_subdomain=$(jq -r '.subdomain' "${CONFIG_FILE}")
  cname_value=$(cat "${CNAME_FILE}" | tr -d '[:space:]')

  # Reconcile subdomain vs CNAME
  if [ "$config_subdomain" != "$cname_value" ]; then
    echo ""
    echo "WARNING: Mismatch between template.config.json and CNAME:"
    echo "  template.config.json subdomain: ${config_subdomain}"
    echo "  CNAME:                          ${cname_value}"
    echo ""
    echo "Which is correct?"
    echo "  1) ${config_subdomain} (from template.config.json)"
    echo "  2) ${cname_value} (from CNAME)"
    read -rp "Choose [1/2]: " CHOICE
    if [ "$CHOICE" = "2" ]; then
      config_subdomain="$cname_value"
      jq --arg v "$config_subdomain" '.subdomain = $v' "${CONFIG_FILE}" > "${CONFIG_FILE}.tmp" \
        && mv "${CONFIG_FILE}.tmp" "${CONFIG_FILE}"
    else
      echo "$config_subdomain" > "${CNAME_FILE}"
    fi
    echo "  ✅ Reconciled: ${config_subdomain}"
  fi

  SUBDOMAIN="$config_subdomain"

  # Parse owner from remote URL
  remote_url=$(git remote get-url origin)
  if [[ "$remote_url" =~ ^git@github\.com:([^/]+)/([^/]+)$ ]]; then
    owner="${BASH_REMATCH[1]}"
    REPO_SLUG="${BASH_REMATCH[2]%.git}"
  elif [[ "$remote_url" =~ ^https://github\.com/([^/]+)/([^/]+)$ ]]; then
    owner="${BASH_REMATCH[1]}"
    REPO_SLUG="${BASH_REMATCH[2]%.git}"
  else
    echo "ERROR: Could not parse GitHub owner from remote URL: ${remote_url}"
    exit 1
  fi

  GITHUB_OWNER="$owner"

  # Write github_owner into config
  jq --arg v "$owner" '.github_owner = $v' "${CONFIG_FILE}" > "${CONFIG_FILE}.tmp" \
    && mv "${CONFIG_FILE}.tmp" "${CONFIG_FILE}"
  OWNER_SET=true
  echo "→ github_owner set to: ${owner}"
}

# ── Step 5: Prompt for subdomain if still placeholder ──────────────

configure_subdomain() {
  cd "${REPO_ROOT}"

  if [ "$SUBDOMAIN" = "subdomain.yourdomain.com" ]; then
    echo ""
    read -rp "Enter subdomain (e.g. blog.example.com): " NEW_SUBDOMAIN
    if [ -z "$NEW_SUBDOMAIN" ]; then
      echo "ERROR: Subdomain cannot be empty."
      exit 1
    fi
    SUBDOMAIN="$NEW_SUBDOMAIN"
    echo "$SUBDOMAIN" > "${CNAME_FILE}"
    jq --arg v "$SUBDOMAIN" '.subdomain = $v' "${CONFIG_FILE}" > "${CONFIG_FILE}.tmp" \
      && mv "${CONFIG_FILE}.tmp" "${CONFIG_FILE}"
    SUBDOMAIN_CONFIGURED=true
  else
    echo "→ Subdomain already configured: ${SUBDOMAIN}"
    SUBDOMAIN_CONFIGURED=true
  fi

  # Commit and push if there are changes
  cd "${REPO_ROOT}"
  if ! git diff --quiet "${CNAME_FILE}" "${CONFIG_FILE}" 2>/dev/null || \
     ! git diff --cached --quiet "${CNAME_FILE}" "${CONFIG_FILE}" 2>/dev/null; then
    git add "${CNAME_FILE}" "${CONFIG_FILE}"
    git commit -m "chore: configure subdomain and github owner"
    git push
    echo "  ✅ Config committed and pushed."
  fi
}

# ── Step 6: Ensure gh-pages branch exists ──────────────────────────

ensure_pages_branch() {
  cd "${REPO_ROOT}"

  if git ls-remote --exit-code origin gh-pages &>/dev/null 2>&1; then
    echo "→ gh-pages branch already exists on remote."
    PAGES_BRANCH_READY=true
    return
  fi

  echo "→ Creating orphan gh-pages branch..."
  git checkout --orphan gh-pages
  git reset --hard
  echo "<html><body>Deploying...</body></html>" > index.html
  git add index.html
  git commit -m "chore: initialise gh-pages branch"
  git push origin gh-pages
  git checkout main
  PAGES_BRANCH_READY=true
  echo "  ✅ gh-pages branch created."
}

# ── Step 7: Enable GitHub Pages via API ────────────────────────────

enable_pages() {
  local http_code

  echo "→ Enabling GitHub Pages..."
  http_code=$(gh api --method POST \
    "/repos/${GITHUB_OWNER}/${REPO_SLUG}/pages" \
    --field "source[branch]=gh-pages" \
    --field "source[path]=/" \
    --silent \
    -w "%{http_code}" 2>/dev/null || true)

  if [ "$http_code" = "409" ]; then
    echo "  ℹ️  GitHub Pages already enabled."
  else
    echo "  ✅ GitHub Pages enabled."
  fi
  PAGES_ENABLED=true

  # Set custom domain
  echo "→ Setting custom domain: ${SUBDOMAIN}..."
  sleep 2
  gh api --method PUT \
    "/repos/${GITHUB_OWNER}/${REPO_SLUG}/pages" \
    --field "cname=${SUBDOMAIN}" \
    --silent
  DOMAIN_SET=true
  echo "  ✅ Custom domain set."

  # Fetch domain verification token
  sleep 2
  VERIFICATION_TOKEN=$(gh api \
    "/repos/${GITHUB_OWNER}/${REPO_SLUG}/pages" \
    --jq '.pending_domain_verification_token // empty')

  if [ -z "${VERIFICATION_TOKEN:-}" ]; then
    echo "  ℹ️  No pending verification token (domain may already be verified)."
    VERIFICATION_TOKEN="<fetch from GitHub → Settings → Pages → Add a domain>"
  else
    echo "  ✅ Verification token fetched."
  fi

  # Poll for HTTPS cert approval (up to 60s)
  echo "→ Waiting for HTTPS certificate approval (up to 60s)..."
  local elapsed=0
  local cert_state=""
  while [ "$elapsed" -lt 60 ]; do
    cert_state=$(gh api "/repos/${GITHUB_OWNER}/${REPO_SLUG}/pages" \
      --jq '.https_certificate.state // "unknown"' 2>/dev/null || echo "unknown")
    if [ "$cert_state" = "approved" ]; then
      break
    fi
    sleep 5
    elapsed=$((elapsed + 5))
  done

  if [ "$cert_state" = "approved" ]; then
    gh api --method PUT \
      "/repos/${GITHUB_OWNER}/${REPO_SLUG}/pages" \
      --field "https_enforced=true" \
      --silent
    HTTPS_STATUS="enabled"
    echo "  ✅ HTTPS enforcement enabled."
  else
    echo "  ⏳ HTTPS cert not yet approved (state: ${cert_state})."
    echo "     Enable HTTPS enforcement manually in Settings → Pages once the cert is issued."
  fi
}

# ── Step 8: Print DNS instructions ─────────────────────────────────

print_dns_instructions() {
  local apex_domain="${SUBDOMAIN#*.}"

  echo ""
  echo "─────────────────────────────────────────────"
  echo "  DNS CONFIGURATION REQUIRED"
  echo "  Add these records at your DNS provider:"
  echo "─────────────────────────────────────────────"
  echo ""
  printf "  %-6s %-50s %s\n" "Type" "Name" "Value"
  printf "  %-6s %-50s %s\n" "CNAME" "${SUBDOMAIN}" "${GITHUB_OWNER}.github.io"
  printf "  %-6s %-50s %s\n" "TXT" "_github-pages-challenge-${GITHUB_OWNER}.${apex_domain}" "${VERIFICATION_TOKEN}"
  echo ""
  echo "  Once added, validate with:"
  echo "  gh workflow run validate-dns.yml"
  echo "─────────────────────────────────────────────"
  echo ""
}

# ── Step 9: Trigger initial deploy ─────────────────────────────────

trigger_deploy() {
  echo "→ Checking if remote main is up to date..."
  local local_sha remote_sha
  local_sha=$(git rev-parse HEAD)
  remote_sha=$(git ls-remote origin refs/heads/main | awk '{print $1}')

  if [ "$local_sha" != "$remote_sha" ]; then
    echo "  ⚠️  Local HEAD does not match remote main. Skipping deploy trigger."
    return
  fi

  echo "→ Triggering initial deploy workflow..."
  gh workflow run deploy.yml
  echo "  ✅ Deploy triggered."
  echo "     NOTE: This will fail if scripts/build.sh has not been implemented — this is expected."
}

# ── Step 10: Print summary ──────────────────────────────────────────

print_summary() {
  echo ""
  echo "─────────────────────────────────────────────"
  echo "  SETUP COMPLETE"
  echo "─────────────────────────────────────────────"
  [ "$GIT_INITIALIZED" = true ]  && echo "  ✅ Git repo initialised" || echo "  ✅ Git repo already existed"
  [ "$REPO_CREATED" = true ]     && echo "  ✅ GitHub repo created: github.com/${GITHUB_OWNER}/${REPO_SLUG}" \
                                 || echo "  ✅ GitHub repo already existed: github.com/${GITHUB_OWNER}/${REPO_SLUG}"
  echo "  ✅ Subdomain configured: ${SUBDOMAIN}"
  echo "  ✅ github_owner set: ${GITHUB_OWNER}"
  [ "$PAGES_BRANCH_READY" = true ] && echo "  ✅ gh-pages branch ready" || echo "  ⚠️  gh-pages branch status unknown"
  [ "$PAGES_ENABLED" = true ]    && echo "  ✅ GitHub Pages enabled"   || echo "  ⚠️  GitHub Pages not enabled"
  [ "$DOMAIN_SET" = true ]       && echo "  ✅ Custom domain set"       || echo "  ⚠️  Custom domain not set"
  echo "  ✅/⏳ HTTPS enforcement: ${HTTPS_STATUS}"
  echo "  ⏳ DNS records — add records printed above at your DNS provider"
  echo "  ⏳ Implement scripts/build.sh, then push to main to deploy"
  echo "─────────────────────────────────────────────"
}

# ── Main ────────────────────────────────────────────────────────────

main() {
  echo "─────────────────────────────────────────────"
  echo "  GitHub Pages subdomain template — setup"
  echo "─────────────────────────────────────────────"
  echo ""

  check_deps
  init_git
  create_github_repo
  check_working_tree
  reconcile_config
  configure_subdomain
  ensure_pages_branch
  enable_pages
  print_dns_instructions
  trigger_deploy
  print_summary
}

main
