#!/usr/bin/env bash
#
# Claude Code Notification hook: a desktop notification when Claude is
# waiting for you (a permission prompt, or idle after answering). The title
# names the project folder, so you can tell sessions apart.
set -uo pipefail

input="$(cat)"
message="$(jq -r '.message // "Claude Code needs your attention"' <<<"$input" 2>/dev/null)" \
  || message="Claude Code needs your attention"
cwd="$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null)" || cwd=""
title="Claude Code"
[[ -n "$cwd" ]] && title="Claude Code · ${cwd##*/}"

case "$(uname -s)" in
  Darwin)
    # Arguments, not string interpolation, so quotes in the message are safe
    osascript \
      -e 'on run argv' \
      -e 'display notification (item 1 of argv) with title (item 2 of argv)' \
      -e 'end run' \
      "$message" "$title" >/dev/null 2>&1
    ;;
  Linux)
    command -v notify-send >/dev/null && notify-send "$title" "$message"
    ;;
esac
exit 0
