#!/usr/bin/env bash
set -euo pipefail

# One-time script: marks this repo as a GitHub Template Repository.
# Run this once on the template repo itself.
# Consumers who use the template do NOT need to run this.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

cd "${REPO_ROOT}"

if ! command -v gh &>/dev/null; then
  echo "ERROR: gh (GitHub CLI) is not installed. https://cli.github.com"
  exit 1
fi

if ! command -v jq &>/dev/null; then
  echo "ERROR: jq is not installed."
  exit 1
fi

if ! gh auth status &>/dev/null; then
  echo "ERROR: gh is not authenticated. Run: gh auth login"
  exit 1
fi

REMOTE_URL=$(git remote get-url origin)
if [[ "$REMOTE_URL" =~ ^git@github\.com:([^/]+)/([^/]+)(\.git)?$ ]]; then
  OWNER="${BASH_REMATCH[1]}"
  REPO="${BASH_REMATCH[2]}"
elif [[ "$REMOTE_URL" =~ ^https://github\.com/([^/]+)/([^/]+)(\.git)?$ ]]; then
  OWNER="${BASH_REMATCH[1]}"
  REPO="${BASH_REMATCH[2]}"
else
  echo "ERROR: Could not parse GitHub owner/repo from remote: ${REMOTE_URL}"
  exit 1
fi

echo "→ Marking ${OWNER}/${REPO} as a GitHub Template Repository..."
gh api --method PATCH "/repos/${OWNER}/${REPO}" --field is_template=true --silent
echo "  ✅ Done. Users can now click 'Use this template' on github.com/${OWNER}/${REPO}"
