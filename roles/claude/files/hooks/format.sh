#!/usr/bin/env bash
#
# Claude Code PostToolUse hook for Write/Edit/MultiEdit: format the file Claude
# just changed, with the formatter its language and project use:
#   *.go        gofmt
#   *.lua       stylua
#   *.php       the project's Pint (vendor/bin/pint with a local PHP, or
#               ./xenv pint in projects that run PHP in Docker)
#   js/ts/css/… the project's own Prettier (node_modules/.bin/prettier)
# Missing formatters are skipped, and a formatter failure never blocks Claude.
set -uo pipefail

# Claude Code doesn't start from zsh: add the usual tool locations
PATH="$HOME/.local/share/mise/shims:$HOME/.local/bin:$HOME/.local/share/nvim/mason/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

input="$(cat)"
file="$(jq -r '.tool_input.file_path // ""' <<<"$input" 2>/dev/null)" || exit 0
[[ -n "$file" && -f "$file" ]] || exit 0

# Nearest ancestor of the file that contains $1
find_up() {
  local dir
  dir="$(cd "$(dirname "$file")" && pwd)" || return 1
  while [[ "$dir" != / ]]; do
    [[ -e "$dir/$1" ]] && { printf '%s\n' "$dir"; return 0; }
    dir="$(dirname "$dir")"
  done
  return 1
}

format_php() {
  local root
  root="$(find_up vendor/bin/pint)" || return 0
  if command -v php >/dev/null; then
    (cd "$root" && vendor/bin/pint --quiet "$file")
  elif [[ -x "$root/xenv" ]]; then
    (cd "$root" && ./xenv pint --quiet "${file#"$root"/}")
  fi
}

format_prettier() {
  local root
  root="$(find_up node_modules/.bin/prettier)" || return 0
  (cd "$root" && node_modules/.bin/prettier --write --log-level warn "$file")
}

case "$file" in
  *.go) command -v gofmt >/dev/null && gofmt -w "$file" ;;
  *.lua) command -v stylua >/dev/null && stylua "$file" ;;
  *.php) format_php ;;
  *.js | *.jsx | *.mjs | *.cjs | *.ts | *.tsx | *.vue | *.css | *.scss | *.html | *.json | *.md | *.yaml | *.yml)
    format_prettier
    ;;
esac >&2 || echo "format hook: formatting $file failed" >&2
exit 0
