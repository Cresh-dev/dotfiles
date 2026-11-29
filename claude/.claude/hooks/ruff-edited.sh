#!/usr/bin/env bash
# PostToolUse hook: lint a Python file right after Claude edits it.
# Exit 2 sends the findings back to Claude, so it fixes them in the same turn.
# No --fix: rewriting the file behind Claude's back would desync its view of it.
set -euo pipefail

# Missing tools must never block an edit: skip silently.
command -v jq >/dev/null || exit 0
command -v ruff >/dev/null || exit 0

file="$(jq -r '.tool_input.file_path // empty')"
case "$file" in
  *.py | *.pyi) ;;
  *) exit 0 ;;
esac
[[ -f "$file" ]] || exit 0

# ruff picks up the project's pyproject.toml/ruff.toml from the file's directory upward.
if ! output="$(ruff check --quiet --no-cache "$file" 2>&1)"; then
  printf 'ruff found issues in %s:\n%s\n' "$file" "$output" >&2
  exit 2
fi
