# Aky dotfiles

Configure Arch Linux, Ubuntu and macOS using Ansible.  
Inspired by [this](https://medium.com/espinola-designs/manage-your-dotfiles-with-ansible-6dbedd5532bb) medium post and related [GitHub repository](https://github.com/kespinola/dotfiles)

## Bootstrap

Run the bootstrap script, optionally passing one or more tags.

> `$ ./bin/bootstrap.sh [tag ...]`
> If no tag is given, all roles are performed.

On the first run the script asks for the machine profile (`personal` or `work`)
and saves it to `~/.config/dotfiles/profile`, so later runs don't ask again.
Pass it explicitly to skip the prompt or to switch a machine to the other profile:

> `$ ./bin/bootstrap.sh --profile work [tag ...]`

`DOTFILES_PROFILE=work` works too; `--profile` wins over it, and both win over
the saved file.

The bootstrap script:

1. On macOS, makes sure the Xcode Command Line Tools are installed.
2. Installs [uv](https://docs.astral.sh/uv/) into `~/.local/bin` if it is missing.
3. Creates a Python 3.13 virtualenv in `~/.local/share/dotfiles/venv` (override with `DOTFILES_VENV`) and installs `ansible-core`.
4. Installs the collections listed in `requirements.yml`.
5. Runs `dotfiles.yml`.

Set `DOTFILES_UPGRADE=1` to upgrade `ansible-core` and the collections.

## Updating

> `$ ./bin/update.sh`

Pulls this repo, updates uv, Ansible and its collections, then runs every task
tagged `update`. A plain bootstrap installs and configures but never upgrades.

- macOS: `brew upgrade` (formulae and casks; apps with their own updater keep
  using it) and `mas upgrade`, then `brew cleanup`. Available macOS updates
  are reported, not installed.
- Linux: apt, pacman, AUR and Flatpak upgrades.
- Everywhere: nvim nightly, zsh (antidote), tmux (TPM) and Neovim (lazy.nvim)
  plugins, mise itself (Linux), AI skills, rustup if present.
- mise command-line tools (`roles/mise/files/tools.toml`: starship, lazygit,
  lazydocker, the Go language servers) move to their newest release. Newer
  runtimes in `roles/mise/files/config.toml` (Go, Node, pnpm, Zig) are
  reported, not applied: bump one with `mise use -g <tool>@<version>`.

Neovim plugin updates change `roles/nvim/files/lazy-lock.json`, and tool
upgrades change `roles/mise/files/tools.toml`: review and commit them.

## Apps (macOS)

Apps and CLI tools that no role installs are listed in
`roles/apps/files/Brewfile`, with per-profile sections. `bin/bootstrap.sh apps`
installs them; apps already installed by hand are taken over by Homebrew
(adopted when the version matches, otherwise replaced by the cask's version).
App Store entries need you signed in to the App Store.

### Ansible vault

All encrypted files share one vault password (vault id `dotfiles`), which
`bin/vault-keyring-client.sh` reads from the macOS Keychain or, on Linux, the
Secret Service keyring (`secret-tool`). The first time it's needed you are
prompted once and it is saved.

`ansible.cfg` sets this up, so from the repository root:

```sh
ansible-vault create roles/<role>/files/<file>
ansible-vault edit   roles/<role>/files/<file>
```

The repository is public: use a long, randomly generated vault password.
Private keys and recovery codes don't belong here even encrypted; keep them in
Bitwarden.

## Common commands/issues

### Import GPG keys

Use the command `gpg --import <keyfile>`

### sudo commands slow to ask for password

The `/etc/hosts` file is missing current hostname. Retrieve it using `hostname` command and add a line to `/etc/hosts`

```
127.0.0.1   localhost <hostname>
```

## macOS settings

`roles/macos/defaults/main.yml` lists the macOS settings (`defaults write`) the
`macos` role applies: Dock, Finder, keyboard repeat, appearance. Add entries
there; `defaults read DOMAIN KEY` shows a setting's current value.

## Claude Code

The `claude` role installs Claude Code, keeps `~/.claude/settings.json` in
line with `roles/claude/defaults/main.yml`, writes `~/.claude/CLAUDE.md` and
links the status line. Skills, agents and rules come from the `ai` role.

Settings you change in Claude Code (`/config`) are kept. The security settings
are re-applied on every run:
- Claude's file tools can't read secrets: `.env` files (templates such as
  `.env.example` stay readable), keys and certificates,
  `~/.ssh`, `~/.aws` and similar.
- Shell commands run in Claude Code's sandbox, which hides the same files.

Hooks, linked into `~/.claude/hooks` from `roles/claude/files/hooks`:
- `guard-bash.sh` denies shell commands that name `.env` files and force
  pushes, and asks before pushes to `main`/`master`, `git reset --hard`,
  `git clean -f` and `git branch -D`.
- `format.sh` formats each file Claude edits: gofmt, stylua, the project's
  Pint or Prettier.
- `notify.sh` sends a desktop notification when Claude is waiting for you.

Test them with `ci/test-claude-hooks.sh`.

Settings too private for this public repo go in the vaulted
`roles/claude/vars/private-<profile>.yml` (`ansible-vault edit …`).

## Linting

CI runs [ansible-lint](https://docs.ansible.com/projects/lint/) (configured in
`.ansible-lint`) and `shellcheck bin/*.sh ci/*.sh roles/claude/files/hooks/*.sh` on every pull request. Locally:

> `$ uvx --from ansible-lint ansible-lint`
> `$ shellcheck bin/*.sh ci/*.sh roles/claude/files/hooks/*.sh`

## Secret scanning

This repository is public, so CI also checks for secrets on every pull request:
- [gitleaks](https://github.com/gitleaks/gitleaks) scans the whole git history.
  Add false positives to `.gitleaksignore` by the fingerprint it reports.
- `ci/check-vault.sh` fails if a file listed in `ci/vaulted-files` isn't
  encrypted. Add new vaulted files to that list.

> `$ gitleaks git --redact .`
> `$ ci/check-vault.sh`
