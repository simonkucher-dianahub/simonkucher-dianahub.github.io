#!/usr/bin/env bash
# Publish new tool installers.
#
# For each tool below, when a newer <prefix><version>.zip appears in its OneDrive folder, this:
#   1. copies it over the tool's fixed installer zip (in place, so the SharePoint share
#      link and its settings are kept; the versioned original is left alone)
#   2. updates that tool's version in public/downloads.js
#   3. commits only that file and pushes to main
#
# Usage: scripts/publish-installers.sh [--dry-run]
# Runs every 5 minutes from the Windows Task Scheduler (see README). Safe to run by hand.

set -euo pipefail

ONEDRIVE_DIR="${INSTALLERS_DIR:-/mnt/c/Users/14774/OneDrive - Simon-Kucher/dianahub}"

# key in downloads.js | folder | versioned file prefix | fixed file the share link points to
TOOLS=(
  "factorstrat|factorstrat|local_factorstrat-|local_factorstrat_installer.zip"
  "quickwins|quickwins|quickwin_local-|quickwin_local_installer.zip"
)

DOWNLOADS_JS="public/downloads.js"
VERSION_MARKER="auto-updated by scripts/publish-installers.sh"
BRANCH="main"
# SSH keys live on the Windows side, so let git use Windows' ssh
export GIT_SSH_COMMAND="/mnt/c/Windows/System32/OpenSSH/ssh.exe -o BatchMode=yes"

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="$HOME/.local/state/dianahub"
LOG="$LOG_DIR/publish-installers.log"
DRY_RUN=0
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=1

mkdir -p "$LOG_DIR"
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
die() { log "ERROR: $*"; exit 1; }

# Only one run at a time
exec 9>"$LOG_DIR/publish-installers.lock"
flock -n 9 || exit 0

cd "$REPO"

# Publish one tool. Runs in a subshell, so `die` only stops this tool.
publish() {
  local key="$1" dir="$ONEDRIVE_DIR/$2" prefix="$3" stable="$4"
  local re="^${prefix//./\\.}([0-9][0-9A-Za-z.-]*)\\.zip\$"
  local line_re="^[[:space:]]*$key: \"[^\"]*\",? // $VERSION_MARKER\$"

  # Newest versioned installer, by version number (not by date)
  local versions="" path name
  for path in "$dir/$prefix"*.zip; do
    [[ -e "$path" ]] || continue
    name="$(basename "$path")"
    [[ "$name" =~ $re ]] && versions+="${BASH_REMATCH[1]}"$'\n'
  done
  local newest
  newest="$(printf '%s' "$versions" | sort -V | tail -n 1)"
  [[ -n "$newest" ]] || die "$key: no $prefix<version>.zip found in $dir"

  local current
  current="$(grep -E "$line_re" "$DOWNLOADS_JS" | sed -E 's/.*: "([^"]*)".*/\1/')"
  [[ -n "$current" ]] || die "$key: could not read its version from $DOWNLOADS_JS"

  # Nothing new, or an older file was dropped in
  [[ "$newest" == "$current" ]] && return 0
  [[ "$(printf '%s\n%s\n' "$current" "$newest" | sort -V | tail -n 1)" == "$newest" ]] || return 0

  local src="$dir/$prefix$newest.zip" dst="$dir/$stable"
  log "$key: new version $newest (site has $current)"

  # Wait until the file has finished downloading
  local size1 size2
  size1="$(stat -c %s "$src")"; sleep 5; size2="$(stat -c %s "$src")"
  if [[ "$size1" != "$size2" || "$size1" == 0 ]]; then
    log "$key: $src is still being written, will try next run"
    return 0
  fi

  # Check the repo before touching anything
  [[ "$(git branch --show-current)" == "$BRANCH" ]] || die "repo is not on $BRANCH"
  git diff --quiet -- "$DOWNLOADS_JS" && git diff --cached --quiet -- "$DOWNLOADS_JS" \
    || die "$DOWNLOADS_JS has uncommitted changes; commit or discard them first"

  if [[ $DRY_RUN -eq 1 ]]; then
    log "$key: dry run: would copy $src over $dst, set version to $newest, commit and push"
    return 0
  fi

  git pull -q --ff-only origin "$BRANCH" >>"$LOG" 2>&1 || die "git pull failed (local main has diverged?)"

  # Overwrite the contents in place (never delete it), so SharePoint keeps the same file
  # and link. Skipped if already identical, so a retry doesn't add another OneDrive version.
  if ! cmp -s -- "$src" "$dst"; then
    cp -- "$src" "$dst"
    cmp -s -- "$src" "$dst" || die "$key: copy to $dst did not match the source"
    log "$key: copied $(basename "$src") over $stable"
  fi

  # If anything fails before the commit, put downloads.js back so the next run starts clean
  restore() { git checkout -q -- "$DOWNLOADS_JS"; die "$1"; }
  sed -i -E "/^[[:space:]]*$key: .*\\/\\/ ${VERSION_MARKER//\//\\/}\$/ s/: \"[^\"]*\"/: \"$newest\"/" "$DOWNLOADS_JS"
  grep -E "$line_re" "$DOWNLOADS_JS" | grep -qF "\"$newest\"" || restore "$key: failed to update version in $DOWNLOADS_JS"

  local tool_name
  tool_name="$(grep -oiE "<h1>[^<]*" "public/tools/$key.html" 2>/dev/null | sed 's/<h1>//I')" || true
  git commit -q -m "${tool_name:-$key} installer $newest" -- "$DOWNLOADS_JS" >>"$LOG" 2>&1 \
    || restore "$key: git commit failed (see log)"
  log "$key: committed $(git rev-parse --short HEAD)"
}

failed=0
for tool in "${TOOLS[@]}"; do
  IFS="|" read -r key folder prefix stable <<<"$tool"
  ( publish "$key" "$folder" "$prefix" "$stable" ) || failed=1
done

# Push any version commits that haven't reached GitLab yet (including ones from a failed earlier push)
if [[ $DRY_RUN -eq 0 && "$(git branch --show-current)" == "$BRANCH" ]] \
   && [[ -n "$(git log "origin/$BRANCH..$BRANCH" --oneline -- "$DOWNLOADS_JS" 2>/dev/null)" ]]; then
  if git push -q origin "$BRANCH" >>"$LOG" 2>&1; then
    log "pushed"
  else
    log "ERROR: push failed; will retry next run"
    failed=1
  fi
fi

exit $failed
