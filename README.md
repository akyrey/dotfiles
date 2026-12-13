# Aky dotfiles

Configure Arch Linux, Ubuntu and macOS using Ansible.  
Inspired by [this](https://medium.com/espinola-designs/manage-your-dotfiles-with-ansible-6dbedd5532bb) medium post and related [GitHub repository](https://github.com/kespinola/dotfiles)

## Bootstrap

Run the bootstrap script, optionally passing one or more tags.

> `$ ./bin/bootstrap.sh [tag ...]`
> If no tag is given, all roles are performed.

On the first run, set the machine profile (`personal` or `work`):

> `$ DOTFILES_PROFILE=personal ./bin/bootstrap.sh`

It is saved to `~/.config/dotfiles/profile`, so later runs don't need it.

The bootstrap script:

1. On macOS, makes sure the Xcode Command Line Tools are installed.
2. Installs [uv](https://docs.astral.sh/uv/) into `~/.local/bin` if it is missing.
3. Creates a Python 3.13 virtualenv in `~/.local/share/dotfiles/venv` (override with `DOTFILES_VENV`) and installs `ansible-core`.
4. Installs the collections listed in `requirements.yml`.
5. Runs `dotfiles.yml`.

Set `DOTFILES_UPGRADE=1` to upgrade `ansible-core` and the collections.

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
