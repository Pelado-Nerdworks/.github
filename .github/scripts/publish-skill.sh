#!/usr/bin/env bash
# Publish one skill folder to skills-hub.ai and clawhub.ai.
# Read-only regarding the repo; only network side effect is publishing to the two registries.
# Tokens come from env: SKILLS_HUB_TOKEN (skills-hub.ai API key), CLAWHUB_TOKEN (clawhub.ai).
# A missing token skips that platform with a warning instead of failing the run.
set -euo pipefail

usage() {
  echo "usage: publish-skill.sh --path <dir> --slug <slug> --name <display-name> --github-repo <url> [--version <v>] [--categories <csv>] [--topics <csv>] [--changelog <text>] [--dry-run]" >&2
  exit 2
}

PATH_DIR="."
SLUG=""
NAME=""
REPO_URL=""
VERSION=""
CATEGORIES="security"
TOPICS="agent-skills,security"
CHANGELOG=""
DRY_RUN="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --path) PATH_DIR="$2"; shift 2 ;;
    --slug) SLUG="$2"; shift 2 ;;
    --name) NAME="$2"; shift 2 ;;
    --github-repo) REPO_URL="$2"; shift 2 ;;
    --version) VERSION="$2"; shift 2 ;;
    --categories) CATEGORIES="$2"; shift 2 ;;
    --topics) TOPICS="$2"; shift 2 ;;
    --changelog) CHANGELOG="$2"; shift 2 ;;
    --dry-run) DRY_RUN="true"; shift ;;
    *) usage ;;
  esac
done

[[ -f "$PATH_DIR/SKILL.md" ]] || { echo "publish-skill.sh: no SKILL.md in $PATH_DIR" >&2; exit 1; }
[[ -n "$SLUG" ]] || SLUG="$(basename "$(cd "$PATH_DIR" && pwd)")"
[[ -n "$NAME" ]] || NAME="$SLUG"
if [[ -z "$VERSION" ]]; then
  VERSION="$(awk '/^---$/{f++;next} f==1 && /^version:/{print $2; exit}' "$PATH_DIR/SKILL.md")"
fi
VERSION="${VERSION:-1.0.0}"
if [[ -z "$CHANGELOG" ]]; then
  CHANGELOG="Publish $NAME $VERSION"
fi
REPO_URL="${REPO_URL:-${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-}}"

echo "Publishing skill: slug=$SLUG name=$NAME version=$VERSION path=$PATH_DIR repo=$REPO_URL dry_run=$DRY_RUN"
[[ -d "$PATH_DIR" ]] || { echo "publish-skill.sh: path not found: $PATH_DIR" >&2; exit 1; }

STATUS_SKILLSHUB="skipped"
STATUS_CLAWHUB="skipped"

# ---- skills-hub.ai -----------------------------------------------------------
if [[ -z "${SKILLS_HUB_TOKEN:-}" ]]; then
  echo "::warning::SKILLS_HUB_TOKEN not set; skipping skills-hub.ai publish"
else
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[dry-run] would run: npx @skills-hub-ai/cli publish '$PATH_DIR' --visibility public --tags '$TOPICS' --github-repo '$REPO_URL'"
    STATUS_SKILLSHUB="dry-run"
  else
    if npx --yes @skills-hub-ai/cli login --api-key "$SKILLS_HUB_TOKEN" \
      && npx --yes @skills-hub-ai/cli publish "$PATH_DIR" \
        --visibility public \
        --tags "$TOPICS" \
        --github-repo "$REPO_URL"; then
      STATUS_SKILLSHUB="published"
    else
      echo "::error::skills-hub.ai publish failed"
      STATUS_SKILLSHUB="failed"
    fi
  fi
fi

# ---- clawhub.ai --------------------------------------------------------------
if [[ -z "${CLAWHUB_TOKEN:-}" ]]; then
  echo "::warning::CLAWHUB_TOKEN not set; skipping clawhub.ai publish"
else
  CLAWHUB_ARGS=(skill publish "$PATH_DIR" --slug "$SLUG" --name "$NAME" --version "$VERSION" --changelog "$CHANGELOG" --categories "$CATEGORIES" --topics "$TOPICS")
  if [[ "$DRY_RUN" == "true" ]]; then
    CLAWHUB_ARGS+=(--dry-run)
  fi
  if CLAWHUB_TOKEN="$CLAWHUB_TOKEN" npx --yes clawhub "${CLAWHUB_ARGS[@]}"; then
    if [[ "$DRY_RUN" == "true" ]]; then STATUS_CLAWHUB="dry-run"; else STATUS_CLAWHUB="published"; fi
  else
    echo "::error::clawhub.ai publish failed"
    STATUS_CLAWHUB="failed"
  fi
fi

# ---- summary -----------------------------------------------------------------
{
  echo "### Skill publish report"
  echo ""
  echo "| Platform | Status |"
  echo "| --- | --- |"
  echo "| skills-hub.ai | $STATUS_SKILLSHUB |"
  echo "| clawhub.ai | $STATUS_CLAWHUB |"
  echo ""
  echo "Slug: \`$SLUG\` — version \`$VERSION\` — dry-run: $DRY_RUN"
} >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"

if [[ "$STATUS_SKILLSHUB" == "failed" || "$STATUS_CLAWHUB" == "failed" ]]; then
  exit 1
fi
exit 0
