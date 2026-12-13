#!/usr/bin/env bash
#
# Converge test for Linux: run inside a fresh ubuntu or archlinux container
# with the repo mounted at /dotfiles. Creates a sudo user, runs
# bin/bootstrap.sh for the roles that work in a container, then runs it again
# and fails unless the second run changed nothing.
#
# Usage (as root in the container): ci/converge.sh [tag ...]
set -euo pipefail

readonly CI_USER=dev
readonly REPO=/dotfiles
readonly DEFAULT_TAGS=(git zsh tmux scripts mise nvim ghostty claude)

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

# What a fresh install has before the dotfiles run; libatomic1 stands in for
# core-setup, which needs systemd and a desktop and isn't run here.
install_prerequisites() {
  # shellcheck source=/dev/null
  . /etc/os-release
  case "$ID" in
    ubuntu | debian)
      export DEBIAN_FRONTEND=noninteractive
      apt-get update -qq
      apt-get install -y -qq sudo git curl ca-certificates python3 libatomic1 >/dev/null
      ;;
    arch)
      pacman -Syu --noconfirm --needed sudo git curl python base-devel >/dev/null
      ;;
    *) die "Unsupported distribution: $ID" ;;
  esac
}

create_user() {
  id "$CI_USER" >/dev/null 2>&1 && return 0
  useradd --create-home --shell /bin/bash "$CI_USER"
  echo "$CI_USER ALL=(ALL) NOPASSWD: ALL" >"/etc/sudoers.d/$CI_USER"
  chmod 0440 "/etc/sudoers.d/$CI_USER"
  # Roles expect the repo at ~/.dotfiles (dotfiles_home)
  ln -sfn "$REPO" "/home/$CI_USER/.dotfiles"
}

# The vaulted roles (ssh, k8s, wakatime) aren't run, so a placeholder
# password is enough for Ansible to load the vault id.
run_bootstrap() {
  local tags="$1" log_file="$2"
  sudo -u "$CI_USER" -H bash -c '
    set -euo pipefail
    echo placeholder >"$HOME/.vault-pass"
    export ANSIBLE_VAULT_IDENTITY_LIST="dotfiles@$HOME/.vault-pass"
    # --ask-become-pass reads an empty password from stdin (NOPASSWD sudo)
    printf "\n" | "$HOME/.dotfiles/bin/bootstrap.sh" --profile personal ${1//,/ }
  ' _ "$tags" 2>&1 | tee "$log_file"
}

changed_count() {
  grep -E '^localhost +:' "$1" | tail -1 | sed -E 's/.*changed=([0-9]+).*/\1/'
}

main() {
  local tags
  if (($# > 0)); then tags="$(IFS=,; echo "$*")"; else tags="$(IFS=,; echo "${DEFAULT_TAGS[*]}")"; fi

  install_prerequisites
  create_user

  log "First run: $tags"
  run_bootstrap "$tags" /tmp/run1.log

  log "Second run: must change nothing"
  run_bootstrap "$tags" /tmp/run2.log
  local changed
  changed="$(changed_count /tmp/run2.log)"
  if [[ "$changed" != "0" ]]; then
    grep -B3 -E '^changed:' /tmp/run2.log | grep -E '^TASK|^changed' >&2 || true
    die "Second run changed $changed task(s): the roles are not idempotent"
  fi
  log "Converged: second run changed nothing"
}

main "$@"
