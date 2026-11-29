#!/usr/bin/env bash
# PreToolUse hook (Bash): block history-rewriting or ref-deleting git pushes.
# Replaces a list of permission globs, which can't match every flag variant
# (e.g. --force-with-lease slipped through). Exit 2 blocks the call and tells Claude why.
set -euo pipefail

# Fail closed: without jq we can't inspect the command, and this is a safety guard.
command -v jq >/dev/null || { echo "guard-git-push: jq missing, cannot inspect command" >&2; exit 2; }

cmd="$(jq -r '.tool_input.command // empty')"

# Only commands that run `git ... push`; [[:space:]] because BSD grep has no \s.
grep -Eq '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+push([[:space:]]|$)' <<<"$cmd" || exit 0

# --force[-with-lease|-if-includes][=...], short flag clusters containing f or d (-f, -uf, -d),
# --mirror, --delete, --prune, +refspec (forced update), :refspec (remote branch deletion).
readonly DANGER='(^|[[:space:]])(--force([-=][^[:space:]]*)?|-[[:alpha:]]*[fd][[:alpha:]]*|--mirror|--delete|--prune|\+[^[:space:]]+|:[^[:space:]]+)([[:space:]]|$)'

# Inspect only push's own arguments, up to the next ; & or |, so that flags of
# other commands in a chain (e.g. `&& rm -rf build`) aren't mistaken for push flags.
args="$(sed -E 's/.*[[:space:]]push([[:space:]]|$)//; s/[;&|].*//' <<<"$cmd")"
if grep -Eq "$DANGER" <<<"$args"; then
  printf 'Blocked by guard-git-push: force push, mirror or remote ref deletion.\nCommand: %s\nAsk the user to run it themselves if really intended.\n' "$cmd" >&2
  exit 2
fi
