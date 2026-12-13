#!/usr/bin/env bash
#
# Ansible Vault client script: prints the vault password for --vault-id <id>,
# reading it from the OS keyring. If it isn't stored yet, prompts for it once
# and saves it.
#
#   macOS: login Keychain (`security`)
#   Linux: Secret Service (`secret-tool`, from libsecret-tools / libsecret)
#   Other: prompts on every run, nothing is stored
#
# Ansible recognises it as a client script because its name ends in -client.*
# Configured in ansible.cfg via vault_identity_list.
#
# Forget a stored password:
#   macOS: security delete-generic-password -s dotfiles-ansible-vault -a <id>
#   Linux: secret-tool clear service dotfiles-ansible-vault vault-id <id>
set -euo pipefail

readonly SERVICE="dotfiles-ansible-vault"
readonly EXIT_NOT_FOUND=2 # tells Ansible the vault id has no password

vault_id="default"
while (($# > 0)); do
  case "$1" in
    --vault-id) vault_id="${2:?--vault-id needs a value}"; shift 2 ;;
    --vault-id=*) vault_id="${1#*=}"; shift ;;
    *) shift ;;
  esac
done

err() { printf '%s\n' "$*" >&2; }

has_tty() { { : </dev/tty; } 2>/dev/null; }

keychain_lookup() {
  case "$(uname -s)" in
    Darwin)
      security find-generic-password -s "$SERVICE" -a "$vault_id" -w 2>/dev/null
      ;;
    *)
      command -v secret-tool >/dev/null 2>&1 || return 1
      secret-tool lookup service "$SERVICE" vault-id "$vault_id" 2>/dev/null
      ;;
  esac
}

# Both tools prompt on the terminal themselves, so the password never appears
# in a process argument list. Prompts go to /dev/tty: stdout is Ansible's.
keychain_store() {
  case "$(uname -s)" in
    Darwin)
      err "Enter the '$vault_id' vault password to save it in the login Keychain."
      # -w as the last argument makes `security` prompt (with confirmation)
      security add-generic-password -s "$SERVICE" -a "$vault_id" \
        -l "Ansible Vault ($vault_id) for dotfiles" -w </dev/tty >/dev/tty
      ;;
    *)
      command -v secret-tool >/dev/null 2>&1 || return 1
      err "Enter the '$vault_id' vault password to save it in the keyring."
      secret-tool store --label="Ansible Vault ($vault_id) for dotfiles" \
        service "$SERVICE" vault-id "$vault_id" </dev/tty >/dev/tty
      ;;
  esac
}

prompt_once() {
  local password
  IFS= read -r -s -p "Vault password ($vault_id): " password </dev/tty
  printf '\n' >/dev/tty
  printf '%s\n' "$password"
}

main() {
  if keychain_lookup; then
    return 0
  fi

  if ! has_tty; then
    err "No '$vault_id' vault password in the keyring and no terminal to ask for it."
    exit "$EXIT_NOT_FOUND"
  fi

  if keychain_store && keychain_lookup; then
    return 0
  fi

  err "No keyring available; the password will not be saved."
  prompt_once
}

main
