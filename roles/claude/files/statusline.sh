#!/usr/bin/env bash
# Claude Code status line — inspired by Powerlevel10k left prompt (dir + git)

input=$(cat)

cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
model=$(echo "$input" | jq -r '.model.display_name // empty')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
session_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
weekly_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')

# Render " label:N%" colored green/yellow/red by threshold; empty if no value.
pct_segment() {
  local label=$1 pct=$2 color
  [ -z "$pct" ] && return
  local n
  n=$(printf '%.0f' "$pct")
  if [ "$n" -ge 80 ]; then
    color=31
  elif [ "$n" -ge 50 ]; then
    color=33
  else
    color=32
  fi
  printf ' \\033[%sm%s:%s%%\\033[0m' "$color" "$label" "$n"
}

# --- directory segment ---
if [ -n "$cwd" ]; then
  # Abbreviate $HOME to ~
  short_dir="${cwd/#$HOME/~}"
else
  short_dir="$(pwd)"
  short_dir="${short_dir/#$HOME/~}"
fi

# --- git segment ---
git_part=""
if git -C "${cwd:-$(pwd)}" rev-parse --git-dir >/dev/null 2>&1; then
  branch=$(git -C "${cwd:-$(pwd)}" symbolic-ref --short HEAD 2>/dev/null \
           || git -C "${cwd:-$(pwd)}" rev-parse --short HEAD 2>/dev/null)
  # Collect status flags (no index lock concerns; read-only operations)
  dirty=$(git -C "${cwd:-$(pwd)}" status --porcelain 2>/dev/null)
  if [ -n "$dirty" ]; then
    git_part=" \033[33m${branch}*\033[0m"
  else
    git_part=" \033[32m${branch}\033[0m"
  fi
fi

# --- model segment ---
model_part=""
if [ -n "$model" ]; then
  model_part=" \033[36m${model}\033[0m"
fi

# --- context + usage segments ---
ctx_part=$(pct_segment ctx "$used_pct")
session_part=$(pct_segment 5h "$session_pct")
weekly_part=$(pct_segment wk "$weekly_pct")

printf "\033[34m%s\033[0m%b%b%b%b%b" "$short_dir" "$git_part" "$model_part" "$ctx_part" "$session_part" "$weekly_part"
