#!/usr/bin/env bash
# Install (symlink) the kit's skills + opsx commands into ~/.claude so they are
# available in every project. Edits in this repo then propagate automatically.
# Usage: ./install.sh [--uninstall]
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="${CLAUDE_HOME:-$HOME/.claude}"
UNINSTALL="${1:-}"

link() {
  local src="$1" dst="$2"
  if [ -e "$dst" ] && [ ! -L "$dst" ]; then
    echo "SKIP (real path exists, not a symlink): $dst" >&2
    return
  fi
  ln -sfn "$src" "$dst"
  echo "linked $dst"
}

unlink_if_ours() {
  local dst="$1" want="$2"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$want" ]; then
    rm "$dst"
    echo "removed $dst"
  fi
}

mkdir -p "$DEST/skills" "$DEST/commands/opsx"

for d in "$KIT"/skills/*/; do
  name="$(basename "$d")"
  if [ "$UNINSTALL" = "--uninstall" ]; then
    unlink_if_ours "$DEST/skills/$name" "${d%/}"
  else
    link "${d%/}" "$DEST/skills/$name"
  fi
done

for f in "$KIT"/commands/opsx/*.md; do
  name="$(basename "$f")"
  if [ "$UNINSTALL" = "--uninstall" ]; then
    unlink_if_ours "$DEST/commands/opsx/$name" "$f"
  else
    link "$f" "$DEST/commands/opsx/$name"
  fi
done

if [ "$UNINSTALL" = "--uninstall" ]; then
  echo "Uninstalled kit symlinks from $DEST."
else
  echo "Installed into $DEST. /opsx:* and the openspec skills are now available everywhere."
fi
