#!/usr/bin/env bash
#
# Fail if a file listed in ci/vaulted-files is missing or not encrypted with
# ansible-vault, so a decrypted secret can't slip into the public repo.
#
# Usage: ci/check-vault.sh
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly REPO
readonly LIST="$REPO/ci/vaulted-files"
readonly HEADER="\$ANSIBLE_VAULT;"

failed=0
while IFS= read -r file; do
  [[ -z "$file" || "$file" == \#* ]] && continue
  if [[ ! -f "$REPO/$file" ]]; then
    echo "::error file=$file::listed in ci/vaulted-files but missing"
    failed=1
  elif [[ "$(head -c "${#HEADER}" "$REPO/$file")" != "$HEADER" ]]; then
    echo "::error file=$file::not encrypted: run ansible-vault encrypt $file"
    failed=1
  else
    echo "ok: $file"
  fi
done <"$LIST"

exit "$failed"
