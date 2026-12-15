# dotfiles

One-shot MacBook bootstrap powered by Ansible.

## Quick start (new Mac)

```sh
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/dapage/dotfiles/main/bootstrap.sh)"
```

Or, after cloning:

```sh
git clone https://github.com/dapage/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./bootstrap.sh
```

`bootstrap.sh` installs Xcode Command Line Tools, Homebrew, Ansible, the
required Galaxy collections, then runs `ansible/playbook.yml`.

## What the playbook does

| Tag | Task |
|---|---|
| `brew` | Ensure Homebrew is present and updated |
| `omz` | Install Oh My Zsh (unattended, keeps repo `.zshrc`) |
| `dirs` | Create `~/Developer`, `~/Developer/{public,private}`, `~/Applications` |
| `dotfiles` | Symlink shell configs from the repo into `$HOME` |
| `macos` | Apply macOS `defaults` (dock autohide, autocorrect off, scroll dir) |
| `git` | Configure git user, default branch, pull behavior |

Scoped runs:

```sh
ansible-playbook ansible/playbook.yml --tags macos
ansible-playbook ansible/playbook.yml --tags dotfiles --check --diff
```

### Updating git identity

`user.name` / `user.email` are only prompted for when unset. To change
them later, pass overrides:

```sh
ansible-playbook ansible/playbook.yml --tags git \
  -e git_user_name="New Name" -e git_user_email="new@example.com"
```

## Updating `Brewfile` from a running system

```sh
./update.sh
```

Rewrites the repo's `Brewfile` from `brew bundle dump`. Review the
diff before committing. (Not to be confused with `bin/update`, which
the `update` shell alias calls to run all package-manager updates.)

## Logging the code server's Claude sessions back in

```sh
claude-relogin            # log in if needed, then turn Remote Control back on
claude-relogin --status   # show login state and the Claude tmux windows
claude-relogin --login    # force a fresh login (e.g. a code was rejected)
claude-relogin --restart  # also restart windows that won't turn Remote Control on
```

Connects over SSH (Tailscale) to the always-on Claude Code tmux sessions on
the code server (`coder@10.0.0.41`; override with `CLAUDE_HOST`), opens the
login page in your local browser, and types the code you paste into the right
window. The server half, `share/claude-relogin-server`, is copied to
`~/.local/bin/claude-relogin` on the server whenever it's missing or out of
date. Tests: `bats tests/claude_relogin.bats`.

## Testing

Unit tests (Linux-friendly, no Mac required):

```sh
ansible-playbook ansible/tests/unit/test_syntax.yml
ansible-playbook ansible/tests/unit/test_dotfiles_list.yml
ansible-playbook ansible/tests/unit/test_brewfile.yml
```

Integration suite (macOS only):

```sh
ansible/tests/integration/run.sh
```

Runs the playbook, verifies post-state, then re-runs to confirm
idempotency (`changed=0`).

## CI

- `.github/workflows/lint.yml` — ansible-lint, yamllint, shellcheck, syntax-check (Ubuntu, every push/PR)
- `.github/workflows/unit-tests.yml` — unit playbooks (Ubuntu, every push/PR)
- `.github/workflows/bootstrap-macos.yml` — `bootstrap.sh --check` end-to-end (macos-14, PR to main/develop + weekly)
- `.github/workflows/integration-macos.yml` — full playbook + verify + idempotency (macos-14, PR to main + weekly)

## Branching

- `main` — release branch; what fresh MacBooks pull.
- `develop` — integration branch; feature branches merge here first.
- feature branches — branch from `develop`, PR into `develop`.

## Manual steps after bootstrap

Some apps can't be Homebrew-managed and need a manual install after
`bootstrap.sh` finishes:

- **MakeMKV** — dropped from `Brewfile`; its cask is permanently disabled
  in Homebrew because the app isn't code-signed and fails the macOS
  Gatekeeper check. Download it directly from
  [makemkv.com](https://www.makemkv.com/) and allow it via
  System Settings → Privacy & Security → "Open Anyway".

## Legacy

`.macos` has been migrated into `ansible/tasks/macos_defaults.yml`.
