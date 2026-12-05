#!/usr/bin/env bash
# Notification hook: tell the user Claude Code is waiting, on macOS or Linux.
# Never fails: a missing notifier must not break the session.
msg="Claude Code ti sta aspettando"
case "$(uname -s)" in
  Darwin)
    osascript -e "display notification \"$msg\" with title \"Claude Code\" sound name \"Glass\"" ;;
  Linux)
    command -v notify-send >/dev/null && notify-send --app-name="Claude Code" "Claude Code" "$msg" ;;
esac
exit 0
