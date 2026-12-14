#!/usr/bin/env bash
#
# Claude Code PreToolUse hook for Bash. A backstop behind the permission rules
# and the sandbox, which can't see what a command does with a file name:
#   deny  commands that name a real environment file (.env, .env.local, …);
#         templates such as .env.example stay allowed
#   deny  git push --force / -f / +refspec (--force-with-lease is allowed)
#   ask   git push to main or master, git reset --hard, git clean -f,
#         git branch -D, git push --delete
#
# The protected file names are globs, one per line, in protected-env-files.txt
# next to this script (written by the claude role from
# claude_env_file_patterns). CLAUDE_HOOK_ENV_PATTERNS overrides the path.
#
# Input: the hook JSON on stdin. Output: a permission decision, or nothing to
# let the normal permission flow decide. Fails open: if the input can't be
# parsed, the sandbox and permission rules still apply.
set -uo pipefail

readonly PROTECTED_BRANCHES_RE='^(main|master)$'

hook_dir="$(cd "$(dirname "$0")" && pwd)"
patterns_file="${CLAUDE_HOOK_ENV_PATTERNS:-$hook_dir/protected-env-files.txt}"

input="$(cat)"
command="$(jq -r '.tool_input.command // ""' <<<"$input" 2>/dev/null)" || exit 0
cwd="$(jq -r '.cwd // ""' <<<"$input" 2>/dev/null)" || cwd=""
[[ -n "$command" ]] || exit 0

decision=""
reason=""

# Drop prose so a commit message that mentions .env or "git push -f" isn't
# taken for the real thing: heredoc bodies, and quoted strings with a space in
# them. A quoted single word such as ".env" is still checked.
strip_prose() {
  printf '%s\n' "$command" | awk '
    skipping {
      if ($0 ~ "^[[:space:]]*" delim "[[:space:]]*$") skipping = 0
      next
    }
    {
      if (match($0, /<<-?[[:space:]]*["\047]?[A-Za-z_][A-Za-z0-9_]*["\047]?/)) {
        delim = substr($0, RSTART, RLENGTH)
        gsub(/<<-?[[:space:]]*|["\047]/, "", delim)
        skipping = 1
      }
      print
    }' | sed -E "s/\"[^\"]*[[:space:]][^\"]*\"//g; s/'[^']*[[:space:]][^']*'//g"
}
scan="$(strip_prose)"

# deny > ask: keep the strongest decision, and the reason that came with it
decide() {
  local new="$1" why="$2"
  if [[ "$decision" == "deny" ]]; then return; fi
  if [[ "$new" == "deny" || -z "$decision" ]]; then
    decision="$new"
    reason="$why"
  fi
}

# --- Environment files ------------------------------------------------------
check_env_files() {
  [[ -r "$patterns_file" ]] || return 0
  local token base pattern
  # Split on whitespace, quotes and shell operators, then compare base names
  while IFS= read -r token; do
    [[ -n "$token" ]] || continue
    base="${token##*/}"
    while IFS= read -r pattern; do
      [[ -n "$pattern" && "$pattern" != \#* ]] || continue
      # shellcheck disable=SC2053 # the pattern is a glob on purpose
      if [[ "$base" == $pattern ]]; then
        decide deny "This command names $base, an environment file with real values. Don't read or change it: ask the user to run the command themselves, or for the variable names only. Templates such as .env.example are fine."
        return
      fi
    done <"$patterns_file"
  done < <(printf '%s\n' "$scan" | tr -s " \t;|&<>()\"'=\`" '\n')
}

# --- git ----------------------------------------------------------------------
current_branch() {
  [[ -n "$cwd" && -d "$cwd" ]] || return 0
  git -C "$cwd" symbolic-ref --quiet --short HEAD 2>/dev/null
}

check_git_push() {
  local arg target has_refspec=0 positional=0
  for arg in "$@"; do
    case "$arg" in
      --force | --force-if-includes) decide deny "git push --force can overwrite commits on the remote. Use --force-with-lease, or ask the user." ;;
      --force-with-lease*) ;;
      --delete | -d) decide ask "git push --delete removes a remote branch." ;;
      --mirror) decide deny "git push --mirror can overwrite or delete every remote branch." ;;
      --*) ;;
      -*f*) decide deny "git push -f can overwrite commits on the remote. Use --force-with-lease, or ask the user." ;;
      -*) ;;
      *)
        positional=$((positional + 1))
        # The first positional argument is the remote; the rest are refspecs
        if ((positional >= 2)); then
          has_refspec=1
          [[ "$arg" == +* ]] && decide deny "A +refspec force-pushes $arg. Use --force-with-lease, or ask the user."
          target="${arg#+}"
          target="${target##*:}"
          target="${target#refs/heads/}"
          [[ "$target" =~ $PROTECTED_BRANCHES_RE ]] && decide ask "This pushes to $target."
        fi
        ;;
    esac
  done
  if ((!has_refspec)); then
    target="$(current_branch)"
    [[ "$target" =~ $PROTECTED_BRANCHES_RE ]] && decide ask "This pushes the current branch, $target."
  fi
  return 0
}

check_git() {
  local subcommand="$1"
  shift
  local arg
  case "$subcommand" in
    push) check_git_push "$@" ;;
    reset)
      for arg in "$@"; do
        [[ "$arg" == --hard ]] && decide ask "git reset --hard discards uncommitted changes."
      done
      ;;
    clean)
      for arg in "$@"; do
        [[ "$arg" == --force || "$arg" =~ ^-[a-zA-Z]*f ]] && decide ask "git clean -f deletes untracked files."
      done
      ;;
    branch)
      for arg in "$@"; do
        [[ "$arg" =~ ^-[a-zA-Z]*D ]] && decide ask "git branch -D deletes a branch even if it isn't merged."
      done
      ;;
  esac
  return 0
}

check_git_segments() {
  local segment i count subcommand
  local -a words
  # One segment per simple command: split on ; && || and |
  while IFS= read -r segment; do
    read -r -a words <<<"$segment" || true
    count=${#words[@]}
    i=0
    while ((i < count)) && [[ "${words[i]}" != git ]]; do i=$((i + 1)); done
    ((i < count)) || continue
    i=$((i + 1))
    # Skip git's own options: -C <path>, -c <name=value>, --git-dir=…
    while ((i < count)); do
      case "${words[i]}" in
        -C | -c) i=$((i + 2)) ;;
        -*) i=$((i + 1)) ;;
        *) break ;;
      esac
    done
    ((i < count)) || continue
    subcommand="${words[i]}"
    check_git "$subcommand" "${words[@]:i+1}"
  done < <(printf '%s\n' "$scan" | awk '{ gsub(/&&|\|\||;|\|/, "\n"); print }')
}

check_env_files
check_git_segments

[[ -n "$decision" ]] || exit 0
jq -nc --arg decision "$decision" --arg reason "$reason" \
  '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: $decision, permissionDecisionReason: $reason}}'
