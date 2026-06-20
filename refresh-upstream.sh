#!/usr/bin/env bash
# Refresh the vendored OpenSpec skills + base opsx commands from the *currently
# installed* openspec CLI. Your custom commands (review-proposals, review-apply)
# are left untouched.
#
# To pull a NEW upstream version:
#   1. upgrade the CLI   (e.g. `brew upgrade openspec`, or however you installed it)
#   2. run this script
#   3. review `git diff`, then commit
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
command -v openspec >/dev/null || { echo "openspec CLI not found on PATH" >&2; exit 1; }
echo "Regenerating from openspec $(openspec --version)…"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
openspec init "$TMP" --tools claude --force >/dev/null
GEN="$TMP/.claude"
[ -d "$GEN/skills" ] || { echo "no skills generated at $GEN/skills" >&2; exit 1; }

# Skills: delete-then-copy so renamed/removed upstream skills are reflected.
rm -rf "$KIT"/skills/openspec-*
cp -R "$GEN"/skills/openspec-* "$KIT/skills/"

# Commands: sync every upstream opsx command EXCEPT our custom additions.
find "$KIT/commands/opsx" -maxdepth 1 -name '*.md' \
  ! -name 'review-proposals.md' ! -name 'review-apply.md' -delete
for f in "$GEN"/commands/opsx/*.md; do
  name="$(basename "$f")"
  case "$name" in review-proposals.md | review-apply.md) continue ;; esac
  cp "$f" "$KIT/commands/opsx/$name"
done

echo "Done. Review changes with:  git -C \"$KIT\" diff"
