#!/usr/bin/env bash
#
# Tests for the Claude Code hooks in roles/claude/files/hooks.
#
# Usage: ci/test-claude-hooks.sh
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly REPO
readonly HOOKS="$REPO/roles/claude/files/hooks"

work="$(mktemp -d "${TMPDIR:-/tmp}/claude-hooks.XXXXXX")"
trap 'rm -rf "$work"' EXIT

# Same globs the claude role writes from claude_env_file_patterns
cat >"$work/patterns.txt" <<'PATTERNS'
.env
.env.local
.env.*.local
.env.production
.envrc
PATTERNS
export CLAUDE_HOOK_ENV_PATTERNS="$work/patterns.txt"

# A repository on main, and one on a feature branch
git init -q -b main "$work/on-main"
git init -q -b feature "$work/on-feature"

failures=0

# expect <decision|none> <cwd> <command>
expect() {
  local want="$1" cwd="$2" command="$3" got
  got="$(jq -nc --arg c "$command" --arg d "$cwd" '{tool_name: "Bash", tool_input: {command: $c}, cwd: $d}' \
    | "$HOOKS/guard-bash.sh" | jq -r '.hookSpecificOutput.permissionDecision // empty')"
  got="${got:-none}"
  if [[ "$got" == "$want" ]]; then
    printf 'ok    %-5s %s\n' "$want" "$command"
  else
    printf 'FAIL  want %s, got %s: %s\n' "$want" "$got" "$command"
    failures=$((failures + 1))
  fi
}

main="$work/on-main"
feature="$work/on-feature"

# Environment files
expect deny "$feature" 'cat .env'
expect deny "$feature" 'grep KEY ./config/.env.local'
expect deny "$feature" 'cat .env.staging.local'
expect deny "$feature" 'source .envrc && make'
expect deny "$feature" 'cat ".env.production"'
expect none "$feature" 'cat .env.example'
expect none "$feature" 'cp .env.example .env.dist'
expect none "$feature" 'git commit -m "Ignore .env files"'
expect none "$feature" "$(printf 'git commit -F - <<%sEOF%s\nNever read .env\nEOF' "'" "'")"

# git push
expect deny "$feature" 'git push --force origin feature'
expect deny "$feature" 'git push -f'
expect deny "$feature" 'git push -uf origin feature'
expect deny "$feature" 'git push origin +feature'
expect deny "$feature" 'git push --mirror'
expect none "$feature" 'git push --force-with-lease origin feature'
expect none "$feature" 'git push -u origin feature'
expect none "$feature" 'git push'
expect ask "$feature" 'git push origin main'
expect ask "$feature" 'git push origin HEAD:refs/heads/master'
expect ask "$feature" 'git push origin --delete old-branch'
expect ask "$main" 'git push'
expect ask "$main" 'git -C . push origin'
expect deny "$main" 'git push --force origin main'
expect none "$feature" 'git commit -m "Never git push -f" && git push'

# Other destructive git commands
expect ask "$feature" 'git reset --hard HEAD~1'
expect none "$feature" 'git reset --soft HEAD~1'
expect ask "$feature" 'git clean -fd'
expect none "$feature" 'git clean -n'
expect ask "$feature" 'git branch -D old'
expect none "$feature" 'git branch -d old'
expect none "$feature" 'ls -la && git status'

# Unparseable input fails open
if [[ -n "$(printf 'not json' | "$HOOKS/guard-bash.sh")" ]]; then
  echo "FAIL  invalid input produced a decision"
  failures=$((failures + 1))
else
  echo "ok    invalid input: no decision"
fi

# format.sh: gofmt a Go file when gofmt is available
if command -v gofmt >/dev/null; then
  printf 'package main\nfunc  main( ) {  }\n' >"$work/main.go"
  jq -nc --arg f "$work/main.go" '{tool_name: "Write", tool_input: {file_path: $f}}' | "$HOOKS/format.sh"
  if [[ -n "$(gofmt -l "$work/main.go")" ]]; then
    echo "FAIL  format.sh left main.go unformatted"
    failures=$((failures + 1))
  else
    echo "ok    format.sh formatted main.go"
  fi
fi

if ((failures)); then
  echo "$failures test(s) failed"
  exit 1
fi
echo "All hook tests passed"
