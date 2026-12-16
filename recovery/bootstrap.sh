#!/usr/bin/env bash
# recovery/bootstrap.sh — one-command disaster recovery for CiaNetIR/agent.
#
# Clones the latest code, copies it into $ROOT (default: $HOME) and then runs
# quick-install.sh. Secrets are NOT created by this script: restore them from
# your out-of-band backup / Saved Messages zip before starting the watcher.
set -euo pipefail

say()  { printf '\033[0;32m[bootstrap]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[bootstrap] ⚠ %s\033[0m\n' "$*" >&2; }
err()  { printf '\033[0;31m[bootstrap] ✗ %s\033[0m\n' "$*" >&2; exit 1; }
usage() {
  cat <<'USAGE'
Usage: recovery/bootstrap.sh [options]

Options:
  --root DIR          install root (default: $HOME)
  --mirror DIR        git clone destination (default: $ROOT/agent-repo)
  --repo URL          repository URL (default: https://github.com/CiaNetIR/agent.git)
  --branch NAME       branch to clone (default: main)
  --token TOKEN       GitHub token for private repos (prefer GITHUB_TOKEN env)
  --force             allow replacing an existing mirror / live files
  --skip-install      only clone and copy files, do not run quick-install.sh
  --skip-start        install dependencies but do not start services
  -h, --help          this help

Examples:
  bash recovery/bootstrap.sh --force
  GITHUB_TOKEN=ghp_... bash recovery/bootstrap.sh --force --skip-start
USAGE
}

ROOT="${HOME:-/root}"
MIRROR=""
REPO="https://github.com/CiaNetIR/agent.git"
BRANCH="main"
TOKEN="${GITHUB_TOKEN:-}"
FORCE=0
SKIP_INSTALL=0
SKIP_START=0

while (($#)); do
  case "$1" in
    --root)         ROOT=${2:?--root needs a directory}; shift 2 ;;
    --mirror)       MIRROR=${2:?--mirror needs a directory}; shift 2 ;;
    --repo)         REPO=${2:?--repo needs a URL}; shift 2 ;;
    --branch)       BRANCH=${2:?--branch needs a name}; shift 2 ;;
    --token)        TOKEN=${2:?--token needs a value}; shift 2 ;;
    --force)        FORCE=1; shift ;;
    --skip-install) SKIP_INSTALL=1; shift ;;
    --skip-start)   SKIP_START=1; shift ;;
    -h|--help)      usage; exit 0 ;;
    *) err "unknown option: $1 (see --help)" ;;
  esac
done

[[ -n "$MIRROR" ]] || MIRROR="$ROOT/agent-repo"
for cmd in git rsync; do
  command -v "$cmd" >/dev/null 2>&1 || err "missing command: $cmd"
done
[[ -d "$MIRROR" && "$FORCE" -eq 0 ]] && \
  err "$MIRROR already exists — use --force to replace it"

TMP_DIR=$(mktemp -d)
trap 'rm -rf "$TMP_DIR"' EXIT
if [[ -n "$TOKEN" ]]; then
  cat > "$TMP_DIR/askpass" <<'ASK'
#!/usr/bin/env bash
printf '%s\n' "${GITHUB_TOKEN:-}"
ASK
  chmod 700 "$TMP_DIR/askpass"
  export GIT_ASKPASS="$TMP_DIR/askpass" GIT_TERMINAL_PROMPT=0
  export GITHUB_TOKEN="$TOKEN"
fi

say "clone $REPO (branch $BRANCH) → $MIRROR"
rm -rf "$MIRROR"
git clone --branch "$BRANCH" --single-branch --depth 1 "$REPO" "$MIRROR"

PROJECT="$ROOT/my-project"
TG_TOOLS="$ROOT/tg-tools"
mkdir -p "$PROJECT" "$TG_TOOLS/watcher/sendq"
say "copy files → $PROJECT and $TG_TOOLS"
rsync -a --delete \
  --exclude node_modules --exclude .next --exclude .git \
  --exclude upload --exclude dev.log --exclude tool-results \
  --exclude 'public/agent-images/' \
  "$MIRROR/my-project/" "$PROJECT/"
rsync -a "$MIRROR/tg-tools/" "$TG_TOOLS/"
cp "$MIRROR/keepalive.sh" "$ROOT/keepalive.sh" 2>/dev/null || true
chmod +x "$TG_TOOLS"/watcher/*.sh "$TG_TOOLS"/*.sh 2>/dev/null || true

if (( SKIP_INSTALL )); then
  say "files ready. Next: restore your secrets, then run: bash $MIRROR/quick-install.sh"
  exit 0
fi

[[ "$(id -u)" -eq 0 ]] || err "quick-install.sh needs root — run with sudo"
say "run quick-install.sh"
CIANET_SKIP_START="$SKIP_START" bash "$MIRROR/quick-install.sh"

if (( SKIP_START )); then
  warn "services not started — start them with the ctl scripts after restoring secrets"
else
  say "done — check the health report above"
fi
