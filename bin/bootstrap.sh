#!/usr/bin/env bash
#
# Bootstrap a new or existing machine.
#
# Usage: bin/bootstrap.sh [tag ...]
#   With no tags every role runs. Tags are joined into a single --tags list.
#
# Environment:
#   DOTFILES_VENV     Virtualenv holding Ansible (default: ~/.local/share/dotfiles/venv)
#   DOTFILES_UPGRADE  Set to 1 to upgrade ansible-core and the collections
#   DOTFILES_PROFILE  Machine profile used by the roles (see group_vars/local)
set -euo pipefail

readonly PYTHON_VERSION="3.13"
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly DOTFILES_DIR
readonly VENV_DIR="${DOTFILES_VENV:-${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/venv}"
readonly UV_BIN_DIR="$HOME/.local/bin"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

ensure_xcode_clt() {
  [[ "$(uname -s)" == "Darwin" ]] || return 0
  xcode-select -p >/dev/null 2>&1 && return 0

  log "Installing Xcode Command Line Tools (required for git and compilers)"
  xcode-select --install || true
  die "Finish the Command Line Tools installer, then re-run $0"
}

ensure_uv() {
  if command -v uv >/dev/null 2>&1; then
    UV="$(command -v uv)"
    return 0
  fi
  if [[ -x "$UV_BIN_DIR/uv" ]]; then
    UV="$UV_BIN_DIR/uv"
    return 0
  fi

  command -v curl >/dev/null 2>&1 || die "curl is required to install uv"
  log "Installing uv into $UV_BIN_DIR"
  # UV_NO_MODIFY_PATH: shell rc files are managed by the zsh role
  curl -LsSf https://astral.sh/uv/install.sh \
    | env UV_INSTALL_DIR="$UV_BIN_DIR" UV_NO_MODIFY_PATH=1 sh
  UV="$UV_BIN_DIR/uv"
}

ensure_ansible() {
  local upgrade="${DOTFILES_UPGRADE:-0}"

  if [[ ! -x "$VENV_DIR/bin/python" ]]; then
    log "Creating Python $PYTHON_VERSION virtualenv in $VENV_DIR"
    "$UV" venv --python "$PYTHON_VERSION" "$VENV_DIR"
    upgrade=1
  fi

  if [[ "$upgrade" == "1" || ! -x "$VENV_DIR/bin/ansible-playbook" ]]; then
    log "Installing ansible-core"
    "$UV" pip install --python "$VENV_DIR/bin/python" --upgrade ansible-core
  fi

  local galaxy_flags=()
  [[ "$upgrade" == "1" ]] && galaxy_flags+=(--upgrade)
  log "Installing Ansible collections"
  "$VENV_DIR/bin/ansible-galaxy" collection install \
    -r "$DOTFILES_DIR/requirements.yml" "${galaxy_flags[@]+"${galaxy_flags[@]}"}"
}

# True when the requested tags select the given tag (or everything).
tags_include() {
  local wanted="$1" tag
  for tag in "${TAGS[@]}"; do
    [[ "$tag" == "all" || "$tag" == "$wanted" ]] && return 0
  done
  return 1
}

vault_args() {
  # tag -> vault id of the encrypted files that tag deploys
  local -a vaults=(
    "k8s:k8s"
    "ssh:ssh"
    "euronovate:ssh"
    "skiperformance:ssh"
    "skiperformance-stage:ssh"
    "wakatime:wakatime"
  )
  local entry id
  local -a seen=()
  for entry in "${vaults[@]}"; do
    id="${entry#*:}"
    tags_include "${entry%%:*}" || continue
    [[ " ${seen[*]-} " == *" $id "* ]] && continue
    seen+=("$id")
    printf '%s\n' "--vault-id" "$id@prompt"
  done
}

main() {
  if (($# == 0)); then
    TAGS=(all)
  else
    TAGS=("$@")
  fi

  ensure_xcode_clt
  ensure_uv
  ensure_ansible

  local -a cmd=(
    "$VENV_DIR/bin/ansible-playbook" "$DOTFILES_DIR/dotfiles.yml"
    --ask-become-pass
    --tags "$(IFS=,; echo "${TAGS[*]}")"
  )
  local arg
  while IFS= read -r arg; do
    cmd+=("$arg")
  done < <(vault_args)

  export ANSIBLE_CONFIG="$DOTFILES_DIR/ansible.cfg"
  log "Running: ${cmd[*]}"
  "${cmd[@]}"

  if command -v terminal-notifier >/dev/null 2>&1; then
    terminal-notifier -title "dotfiles: Bootstrap complete" \
      -message "Successfully set up dev environment."
  fi
}

main "$@"
