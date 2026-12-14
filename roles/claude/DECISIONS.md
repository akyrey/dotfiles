# Claude Code role: decisions to review

Choices made while building `roles/claude` without you around. Each one says
what was picked, why, and how to change it. Tick the box when you agree, or
leave a note.

## How the settings are managed

- [ ] **`~/.claude/settings.json` is merged, not linked or templated.**
  Claude Code and `/config` write to this file, so a symlink into the repo
  would get personal changes committed, and a template would overwrite them
  on every run. Each run:
  - fills in `claude_settings_defaults` only where the file has no value (theme, tui)
  - always applies `claude_settings_enforced` (security, status line, attribution)
  - adds enforced list entries to the existing lists without removing your own

  Downside: deleting a deny rule from the defaults doesn't remove it from
  machines that already have it. Delete it by hand there.
- [ ] **No managed settings.** `/Library/Application Support/ClaudeCode/managed-settings.json`
  (root-owned, can't be overridden) would be stronger. It also takes sudo to
  change and shows "managed by your organization" in the UI. User settings
  are enough here: deny rules always beat project allow rules.

## Secrets Claude can't read

- [ ] **`.env.*` blocks `.env.example` too.** Permission deny rules can't
  have exceptions ("an allow rule can't carve an exception out of a deny
  rule"), so it's all or nothing. I picked safe over handy: paste the
  example file when Claude needs it. To allow templates, replace `.env.*` in
  `claude_secret_file_patterns` with an explicit list (`.env.local`,
  `.env.production`, `.env.testing`, …).
  Your work settings say core-api's `.env.example` holds real credentials,
  which argues for keeping it blocked.
- [ ] **`*.mdenc` (encrypted Obsidian notes) is denied everywhere**, taken from
  your work settings. Read rules also cover Edit, so the `Edit(//**/*.mdenc)`
  rule already in your work file is redundant; it stays because the merge
  never removes entries.
- [ ] **All of `~/.ssh` is denied**, not just private keys, because key
  file names vary (your personal key isn't called `id_*`). Claude can't read
  `~/.ssh/config` either; the ssh role's copy in this repo is still readable.
- [ ] **`~/*-signing` (personal profile)**: `dunlin-signing`,
  `saldo-signing` and `whimbrel-signing` look like app-signing material, so
  they're denied. `*.p8` / `*.p12` / `*.keystore` / `*.jks` are denied anywhere too.
- [ ] **`auth.json` and `credentials.json` are denied anywhere.** These are
  Composer's private-package tokens and service-account keys. They can catch
  innocent files with the same name.
- [ ] **`*.key` and `*.pem` are denied anywhere.** That includes test
  fixtures and public certificates saved as `.pem`.
- [ ] **`~/.config/gh/hosts.yml` is denied to Claude's file tools but not to
  shell commands**, otherwise sandboxed `gh` commands couldn't tell who is
  logged in.

## Sandbox (the real boundary for shell commands)

- [ ] **The sandbox is on (`sandbox.enabled: true`).** Permission rules only
  stop Claude's own tools and the shell commands Claude Code can parse
  (`cat .env`); a `python -c` or `grep -r` gets around them. The sandbox
  enforces `denyRead` at the OS level for every command it runs.
  - This is the biggest behaviour change. Commands that write outside the
    project, or reach hosts not in `allowedDomains`, prompt or retry outside
    the sandbox with your approval.
  - `allowUnsandboxedCommands` is left on (the default), so you can approve
    that retry. Setting it to `false` would be strict mode.
  - To turn the sandbox off: `sandbox: { enabled: false }` in
    `claude_settings_profile.<profile>`.
- [ ] **`.env` files are hidden from shell commands only under
  `~/personal` and `~/work`** (`claude_project_roots`). On Linux, sandbox
  globs can't start with `**`, so a whole-disk `**/.env` covers nothing
  there. Claude's own file tools deny `.env` everywhere.
- [ ] **Pre-allowed hosts**: GitHub, npm, Go proxy, PyPI, crates.io and
  Packagist, so installs and `git fetch` over HTTPS don't prompt. SSH
  remotes (`git@github.com:`) still go outside the sandbox.
- [ ] **Secret environment variables removed from sandboxed commands**:
  `GITHUB_TOKEN`, `GH_TOKEN`, the AWS keys, `NPM_TOKEN`, `ANTHROPIC_API_KEY`
  and `OPENAI_API_KEY`. Anything that needs them runs outside the sandbox
  with approval.
- [ ] **Ubuntu 24.04 AppArmor** can stop bubblewrap from creating user
  namespaces. The docs mention it; I haven't added an AppArmor profile. If
  `/sandbox` reports it unavailable on a Pop!_OS/Ubuntu machine, that's the
  cause.

## Other settings

- [ ] **`permissions.blockWritesOutsideWorkingDirectories: true`**: Claude's
  Write/Edit tools can't touch files outside the folders a session works in
  (Claude Code's own files excepted). For dotfiles work, start Claude in
  `~/.dotfiles` rather than `~`.
- [ ] **Bypass mode is still allowed.** `disableBypassPermissionsMode`
  would block it, but T3 Code runs sessions in bypass mode, so I left it alone.
- [ ] **`attribution.commit: ""`**: no Co-Authored-By trailer, as you asked
  earlier. PR descriptions keep Claude Code's default footer. Set
  `attribution.pr: ""` to drop that too.
- [ ] **`enableAllProjectMcpServers: false`**: a repo's `.mcp.json` can't
  start servers without you approving each one. This is already the default;
  it's written down so a project can't switch it on.
- [ ] **No Bash deny rules** such as `Bash(curl *)`. The docs say Bash rules
  match command text, so `/usr/bin/curl` or `sh -c` gets around them, and
  they "aren't a security boundary". The sandbox is.
- [ ] **No hooks yet.** A PreToolUse hook could block more patterns, but it
  would mostly repeat the sandbox. Say if you want one, e.g. to scan
  `git commit` diffs for secrets.

## Install

- [ ] **Claude Code comes from the native installer**
  (`https://claude.ai/install.sh`). It only runs when `~/.local/bin/claude`
  is missing. That's how it's installed on this Mac already, and it updates
  itself. It runs a downloaded script, which is the vendor-supported route;
  the Homebrew cask `claude-code` is the checksummed alternative on macOS.

## Personal vs work

- [ ] **The profiles barely differ yet**:
  - personal adds the `~/*-signing` deny
  - work adds a `CLAUDE.md` note about keeping employer code inside the task

  The hooks are in place: `claude_settings_profile.<profile>` for settings,
  `claude_profile_secret_home_paths` for secrets, and the `{% if %}` block in
  `templates/CLAUDE.md.j2`. Questions for you:
  - Work model/provider: Bedrock/Vertex (`env`, `apiKeyHelper`), or the same account?
  - Work attribution: does your employer want the Co-Authored-By trailer kept?
  - MCP servers per profile, e.g. Jira at work? User-scope MCP servers live in
    `~/.claude.json`, which also holds session state, so they'd need
    `claude mcp add --scope user` tasks rather than a file.
  - Extra secret folders on the work laptop.

- [ ] **Work-only settings live in a vaulted file**, `vars/private-work.yml`,
  because the repo is public and they name your work email, a client project
  and internal services:
  - enforced: the deny rules and sandbox `denyRead` for the "Payment
    channels" Obsidian note, and `./xenv` in `sandbox.excludedCommands`
  - defaults only: the `autoMode.environment` block, so Claude Code can keep
    rewriting it without the role fighting back

  Edit with `ansible-vault edit roles/claude/vars/private-work.yml`. A
  `private-personal.yml` would be picked up the same way. That
  `autoMode.environment` replaces the built-in classifier context and only
  describes core-api; add a `"$defaults"` entry if you want the built-in
  context too.
- [ ] **Model and effort are seeded for both profiles** from your work
  settings: `model: opus`, `effortLevel: high`, and `medium` for
  `claude-opus-5-5` in `modelSettings`. They're defaults, so `/model` and
  `/effort` changes stick. Top-level `effortLevel` doesn't apply to Opus 5.5,
  which is why `modelSettings` carries the real value.
- [ ] **`docker` (all profiles) and `./xenv` (work) run outside the sandbox.**
  Inside it they can't reach the Docker socket, and a container can mount any
  host path anyway, so the sandbox wouldn't contain them. They still go
  through normal permission prompts. If `./xenv artisan …` still triggers
  sandbox errors, the exclusion matches differently than expected: tell me
  and I'll switch to `network.allowUnixSockets` for the Docker socket.

## Also changed

- [ ] **The global gitignore now ignores `.env`, `.env.local`,
  `.env.*.local`, `.envrc`, `.claude/settings.local.json` and
  `CLAUDE.local.md`.** This only affects untracked files, so `.env.example`
  and already tracked files are fine.
