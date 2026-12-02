#!/usr/bin/env bash
# Publish a new FactorStrat installer.
#
# When a newer local_factorstrat-<version>.zip appears in the OneDrive folder, this:
#   1. copies it over local_factorstrat_installer.zip (in place, so the SharePoint
#      share link and its settings are kept; the versioned original is left alone)
#   2. updates the factorstrat version in public/downloads.js
#   3. commits only that file and pushes to main
#
# Usage: scripts/publish-factorstrat.sh [--dry-run]
# Runs every 5 minutes from the Windows Task Scheduler (see README). Safe to run by hand.

set -euo pipefail

INSTALLER_DIR="${FACTORSTRAT_DIR:-/mnt/c/Users/14774/OneDrive - Simon-Kucher/dianahub/factorstrat}"
STABLE_NAME="local_factorstrat_installer.zip"
VERSIONED_RE='^local_factorstrat-([0-9][0-9A-Za-z.-]*)\.zip$'
DOWNLOADS_JS="public/downloads.js"
VERSION_MARKER="auto-updated by scripts/publish-factorstrat.sh"
BRANCH="main"
# SSH keys live on the Windows side, so let git use Windows' ssh
export GIT_SSH_COMMAND="/mnt/c/Windows/System32/OpenSSH/ssh.exe -o BatchMode=yes"

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="$HOME/.local/state/dianahub"
LOG="$LOG_DIR/publish-factorstrat.log"
DRY_RUN=0
[[ "${1:-}" == "--dry-run" ]] && DRY_RUN=1

mkdir -p "$LOG_DIR"
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
die() { log "ERROR: $*"; exit 1; }

# Only one run at a time
exec 9>"$LOG_DIR/publish-factorstrat.lock"
flock -n 9 || exit 0

cd "$REPO"

# Newest versioned installer, by version number (not by date)
newest=""
for path in "$INSTALLER_DIR"/local_factorstrat-*.zip; do
  [[ -e "$path" ]] || continue
  name="$(basename "$path")"
  [[ "$name" =~ $VERSIONED_RE ]] && newest+="${BASH_REMATCH[1]}"$'\n'
done
newest="$(printf '%s' "$newest" | sort -V | tail -n 1)"
[[ -n "$newest" ]] || die "no local_factorstrat-<version>.zip found in $INSTALLER_DIR"

current="$(grep -F "$VERSION_MARKER" "$DOWNLOADS_JS" | sed -E 's/.*"([^"]*)".*/\1/')"
[[ -n "$current" ]] || die "could not read the factorstrat version from $DOWNLOADS_JS"

if [[ "$newest" == "$current" ]]; then
  # Nothing new. Finish a push that failed last time, if any.
  if [[ $DRY_RUN -eq 0 ]] && [[ -n "$(git log "origin/$BRANCH..$BRANCH" --oneline -- "$DOWNLOADS_JS" 2>/dev/null)" ]]; then
    log "retrying push of earlier commit"
    git push origin "$BRANCH" >>"$LOG" 2>&1 || die "push failed"
    log "pushed"
  fi
  exit 0
fi

# Don't jump backwards if an older file was dropped in
if [[ "$(printf '%s\n%s\n' "$current" "$newest" | sort -V | tail -n 1)" != "$newest" ]]; then
  exit 0
fi

src="$INSTALLER_DIR/local_factorstrat-$newest.zip"
dst="$INSTALLER_DIR/$STABLE_NAME"
log "new version $newest (site has $current)"

# Wait until the file has finished downloading
size1="$(stat -c %s "$src")"; sleep 5; size2="$(stat -c %s "$src")"
if [[ "$size1" != "$size2" || "$size1" == 0 ]]; then
  log "$src is still being written, will try next run"
  exit 0
fi

# Check the repo before touching anything
[[ "$(git branch --show-current)" == "$BRANCH" ]] || die "repo is not on $BRANCH"
git diff --quiet -- "$DOWNLOADS_JS" && git diff --cached --quiet -- "$DOWNLOADS_JS" \
  || die "$DOWNLOADS_JS has uncommitted changes; commit or discard them first"

if [[ $DRY_RUN -eq 1 ]]; then
  log "dry run: would copy $src over $dst, set version to $newest, commit and push"
  exit 0
fi

git pull --ff-only origin "$BRANCH" >>"$LOG" 2>&1 || die "git pull failed (local main has diverged?)"

# Overwrite the contents in place (never delete it), so SharePoint keeps the same file and link
# (skipped if already identical, so a retry doesn't add another OneDrive version)
if ! cmp -s -- "$src" "$dst"; then
  cp -- "$src" "$dst"
  cmp -s -- "$src" "$dst" || die "copy to $dst did not match the source"
  log "copied $(basename "$src") over $STABLE_NAME"
fi

# If anything fails before the commit, put downloads.js back so the next run starts clean
restore() { git checkout -q -- "$DOWNLOADS_JS"; die "$1"; }
sed -i -E "\|$VERSION_MARKER| s/\"[^\"]*\"/\"$newest\"/" "$DOWNLOADS_JS"
grep -qF "\"$newest\" // $VERSION_MARKER" "$DOWNLOADS_JS" || restore "failed to update version in $DOWNLOADS_JS"

git commit -q -m "FactorStrat installer $newest" -- "$DOWNLOADS_JS" >>"$LOG" 2>&1 || restore "git commit failed (see log)"
log "committed $(git rev-parse --short HEAD)"
git push origin "$BRANCH" >>"$LOG" 2>&1 || die "push failed; will retry next run"
log "pushed"
