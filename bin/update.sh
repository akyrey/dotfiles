#!/usr/bin/env bash
#
# Update everything the dotfiles manage: pull the repo, upgrade uv, Ansible and
# its collections, then run every task tagged `update`:
#   - Homebrew formulae and casks, App Store apps (macOS)
#   - apt / pacman / AUR / Flatpak packages (Linux)
#   - nvim nightly, zsh, tmux and Neovim plugins, AI skills
#   - mise: command-line tools move to their newest release (written back to
#     roles/mise/files/tools.toml); newer runtimes are reported
#
# Usage: bin/update.sh [--profile personal|work]
#
# Environment:
#   DOTFILES_PULL  Set to 0 to skip `git pull` of the dotfiles repo
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly DOTFILES_DIR
readonly UV_BIN="$HOME/.local/bin/uv"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }

pull_dotfiles() {
  [[ "${DOTFILES_PULL:-1}" == "1" ]] || return 0
  git -C "$DOTFILES_DIR" rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1 || {
    warn "The dotfiles branch has no upstream: skipping git pull"
    return 0
  }

  log "Pulling the dotfiles repo"
  git -C "$DOTFILES_DIR" pull --ff-only --autostash \
    || warn "git pull failed (diverged branch?): continuing with the local checkout"
}

# bootstrap.sh installs uv here when Homebrew doesn't provide it
update_uv() {
  [[ -x "$UV_BIN" ]] || return 0
  log "Updating uv"
  "$UV_BIN" self update --quiet || warn "uv self update failed"
}

main() {
  pull_dotfiles
  update_uv

  DOTFILES_UPGRADE=1 exec "$DOTFILES_DIR/bin/bootstrap.sh" "$@" update
}

main "$@"
