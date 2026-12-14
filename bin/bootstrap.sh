#!/usr/bin/env bash
#
# Bootstrap a new or existing machine.
#
# Usage: bin/bootstrap.sh [--profile personal|work] [tag ...]
#   With no tags every role runs. Tags are joined into a single --tags list.
#
# Machine profile, first match wins:
#   1. --profile NAME (also switches a machine to another profile)
#   2. DOTFILES_PROFILE
#   3. the profile saved by an earlier run (~/.config/dotfiles/profile)
#   4. an interactive prompt
#
# Environment:
#   DOTFILES_VENV     Virtualenv holding Ansible (default: ~/.local/share/dotfiles/venv)
#   DOTFILES_UPGRADE  Set to 1 to upgrade ansible-core and the collections
#   DOTFILES_PROFILE  Machine profile, if --profile is not given
#
# Vaulted files share one password, read from the OS keyring by
# bin/vault-keyring-client.sh (prompted for and saved on first use).
set -euo pipefail

readonly PYTHON_VERSION="3.13"
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly DOTFILES_DIR
readonly VENV_DIR="${DOTFILES_VENV:-${XDG_DATA_HOME:-$HOME/.local/share}/dotfiles/venv}"
readonly UV_BIN_DIR="$HOME/.local/bin"
# Keep in sync with dotfiles_profiles and dotfiles_profile_file in group_vars/local
readonly PROFILES=(personal work)
readonly PROFILE_FILE="$HOME/.config/dotfiles/profile"

# ansible-core (2.22) imports cryptography's deprecated DSA classes, which
# prints a CryptographyDeprecationWarning on every command. Drop that one
# warning until ansible-core stops importing them.
export PYTHONWARNINGS="${PYTHONWARNINGS:+$PYTHONWARNINGS,}ignore:DSA is deprecated"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

usage() {
  sed -n '3,18p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

is_known_profile() {
  local candidate
  for candidate in "${PROFILES[@]}"; do
    [[ "$candidate" == "$1" ]] && return 0
  done
  return 1
}

prompt_profile() {
  [[ -t 0 ]] || die "No machine profile set. Pass --profile $(IFS='|'; echo "${PROFILES[*]}")"

  local answer
  while true; do
    read -rp "Machine profile (${PROFILES[*]}): " answer
    if is_known_profile "$answer"; then
      PROFILE="$answer"
      return 0
    fi
    printf 'Unknown profile %s\n' "'$answer'" >&2
  done
}

# Sets PROFILE from the flag, the environment, the saved file or a prompt.
resolve_profile() {
  PROFILE="${PROFILE_FLAG:-${DOTFILES_PROFILE:-}}"
  if [[ -z "$PROFILE" && -r "$PROFILE_FILE" ]]; then
    PROFILE="$(tr -d '[:space:]' <"$PROFILE_FILE")"
  fi
  [[ -n "$PROFILE" ]] || prompt_profile
  is_known_profile "$PROFILE" \
    || die "Unknown profile '$PROFILE'. Expected one of: ${PROFILES[*]}"
}

parse_args() {
  PROFILE_FLAG=""
  TAGS=()
  while (($# > 0)); do
    case "$1" in
      --profile)
        (($# > 1)) || die "--profile needs a value: ${PROFILES[*]}"
        PROFILE_FLAG="$2"
        shift 2
        ;;
      --profile=*)
        PROFILE_FLAG="${1#--profile=}"
        shift
        ;;
      -h | --help)
        usage
        exit 0
        ;;
      --)
        shift
        TAGS+=("$@")
        break
        ;;
      -*) die "Unknown option '$1' (see --help)" ;;
      *)
        TAGS+=("$1")
        shift
        ;;
    esac
  done
  ((${#TAGS[@]} > 0)) || TAGS=(all)
}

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

main() {
  parse_args "$@"
  resolve_profile
  log "Machine profile: $PROFILE"

  ensure_xcode_clt
  ensure_uv
  ensure_ansible

  local -a cmd=(
    "$VENV_DIR/bin/ansible-playbook" "$DOTFILES_DIR/dotfiles.yml"
    --ask-become-pass
    --tags "$(IFS=,; echo "${TAGS[*]}")"
  )

  # ansible.cfg resolves the vault client script relative to the repo root
  cd "$DOTFILES_DIR"
  export ANSIBLE_CONFIG="$DOTFILES_DIR/ansible.cfg"
  export DOTFILES_PROFILE="$PROFILE"
  log "Running: ${cmd[*]}"
  "${cmd[@]}"

  if command -v terminal-notifier >/dev/null 2>&1; then
    terminal-notifier -title "dotfiles: Bootstrap complete" \
      -message "Successfully set up dev environment."
  fi
}

main "$@"
