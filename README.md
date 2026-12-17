# dotfiles

Personal dotfiles for macOS and Linux. Symlink-based — no dotbot or stow.

## Quick Start

New machine bootstrap (installs Homebrew, 1Password, clones repo, runs
`install.sh`):

```bash
/bin/bash <(wget --no-cache -qO- https://raw.githubusercontent.com/nikitabarskov/dotfiles/main/bootstrap.sh)
```

Re-apply dotfiles on an existing machine (idempotent):

```bash
bash ./install.sh
```

## Daily Commands

```bash
just fix          # format + lint (mise fmt then biome check --unsafe --write)
just upgrade      # bump all mise tool versions
just lock         # regenerate mise.lock for linux-x64 and macos-arm64
```

## Structure

| Path                       | Purpose                                                             |
| -------------------------- | ------------------------------------------------------------------- |
| `install.sh`               | Symlinks everything into `$HOME` and `~/.config/`                   |
| `bootstrap.sh`             | One-time new-machine setup                                          |
| `justfile`                 | Task runner                                                         |
| `.miserc.toml`             | Project-level early mise settings                                   |
| `mise.toml`                | Tool versions (biome, claude, codex, rtk, just)                     |
| `.config/mise/`            | Global mise tools, lockfile, and early settings                     |
| `.config/agents/AGENTS.md` | Global AI agent instructions (symlinked to Claude, OpenCode, Codex) |
| `.config/git/`             | Per-context git configs (nikitabarskov, hirn.studio, deepinsight)   |
| `.config/homebrew/`        | `darwin.Brewfile` and `linux.Brewfile`                              |

## Platform Notes

- **macOS**: links `aerospace.toml`, `darwin.Brewfile`; creates 1Password SSH
  sign at `/opt/1Password/op-ssh-sign`
- **Linux**: links `i3/config`, `linux.Brewfile`, GTK/HiDPI settings,
  `xprofile`, `Xresources`

## Formatting

Biome handles JSON files. Indent style is **tabs**. Run `just fix` before
committing — it both formats and lints. `biome.json` exempts
`.config/zed/settings.json` to allow comments and trailing commas.

## Global agent instructions

`.config/agents/AGENTS.md` is the single source of truth for global coding
preferences, principles, and shared tool instructions (sem, inspect, fff, RTK).
`install.sh` symlinks it to:

- `~/.claude/CLAUDE.md`
- `~/.config/opencode/AGENTS.md`
- `~/.codex/AGENTS.md`

Edit `.config/agents/AGENTS.md` to update global preferences; re-run
`install.sh` to propagate (symlinks mean it's live immediately).

**Do not run `rtk init --global`** — it replaces `~/.claude/CLAUDE.md` with a
real file, breaking the symlink. RTK instructions are managed manually in
`.config/agents/AGENTS.md`. If the symlink breaks, restore it with
`bash ./install.sh`.

## Agent skills

Personal skills live in
[nikitabarskov/skills](https://github.com/nikitabarskov/skills), checked out at
`~/personal/skills`. `install.sh` installs them with the
[`skills`](https://github.com/vercel-labs/skills) CLI (from mise) into
`~/.agents/skills`. Codex and OpenCode read that folder. Claude Code gets one
symlink for each skill in `~/.claude/skills`.

Add or change a skill in the skills repository, push, then run:

```bash
skills update --global --yes
```

### Migration from `.agents/skills`

Skills used to live in this repository at `.agents/skills`, and `install.sh`
linked `~/.agents` and `~/.claude/skills` to that folder. They moved to
[nikitabarskov/skills](https://github.com/nikitabarskov/skills), with the same
skill names.

To migrate a machine that ran an older `install.sh`, on macOS or Linux:

```bash
git pull
mise install
bash ./install.sh
```

`install.sh` runs `scripts/cleanup-skills-migration.sh` first. To clean up
without the rest of `install.sh`, run the script by itself, then install the
skills:

```bash
bash ./scripts/cleanup-skills-migration.sh
skills add nikitabarskov/skills --global -a claude-code -a codex -a opencode --skill '*' --yes
```

The script:

- Removes the `~/.agents` and `~/.claude/skills` symlinks that point into this
  repository. It keeps symlinks that point anywhere else.
- Deletes the leftover `.agents/` folder in this repository. It holds only
  copies that Claude syncs again by itself.
- Stops without changes to `.agents/` if git still tracks files there, because
  that means the checkout is older than the migration.

The script is safe to run more than once. Remove it and this section when every
machine has migrated.

## Git signing

SSH signing via 1Password. Socket at `~/.1password/agent.sock`. Per-context git
configs in `.config/git/` with includes for `nikitabarskov`, `hirn.studio`, and
`deepinsight` identities.

## Links

| Link                                                                                                                                    | Summary                                                                                                                                                                                                                 |
| --------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| [anishathalye/dotbot](https://github.com/anishathalye/dotbot)                                                                           | Lightweight dotfiles bootstrapper. Uses a YAML config to symlink, create dirs, and run shell commands. No external dependencies; ships as a git submodule or PyPI package.                                              |
| [Using GNU Stow to manage your dotfiles](https://brandon.invergo.net/news/2012-05-26-using-gnu-stow-to-manage-your-dotfiles.html)       | Classic article showing how to use GNU Stow to symlink dotfiles from a versioned subdirectory into `$HOME`. Simpler alternative to dedicated dotfile managers.                                                          |
| [MikeMcQuaid/strap](https://github.com/MikeMcQuaid/strap)                                                                               | Script to bootstrap a minimal macOS dev system: enables FileVault/firewall/TouchID sudo, installs Xcode CLT and Homebrew, runs macOS updates, and optionally installs a `~/github/username/dotfiles` repo and Brewfile. |
| [Brew Bundle Brewfile Tips](https://gist.github.com/ChristopherA/a579274536aab36ea9966f301ff14f3f)                                      | Comprehensive guide to `brew bundle`: creating/restoring Brewfiles, using `mas` for App Store apps, `buo/cask-upgrade` for GUI app upgrades, and managing multiple Brewfiles per machine profile.                       |
| [mac-upgrade.sh](https://gist.github.com/arturmartins/f779720379e6bd97cac4bbe1dc202c8b#file-mac-upgrade-sh)                             | Single-command macOS upgrade script: runs `brew update`, `brew upgrade`, `brew cu --all`, `mas upgrade`, `brew cleanup`, then dumps the result back to a Brewfile.                                                      |
| [buo/homebrew-cask-upgrade](https://github.com/buo/homebrew-cask-upgrade)                                                               | `brew cu` — interactive Homebrew Cask upgrade tool with version pinning, auto-update app filtering, and `--all`/`--yes`/`--cleanup` flags. Fills the gap left by native `brew upgrade` for casks.                       |
| [GNU tools in macOS instead of FreeBSD tools](https://gist.github.com/skyzyx/3438280b18e4f7c490db8a2a2ca0b9da)                          | How to install GNU coreutils/sed/tar/grep via Homebrew and prepend their `gnubin` paths so they shadow the BSD defaults on macOS.                                                                                       |
| [dotfiles — Document and automate your Macbook setup](https://about.gitlab.com/blog/dotfiles-document-and-automate-your-macbook-setup/) | GitLab blog post on dotfiles philosophy, structure, and automation: ZSH + Oh My Zsh, Homebrew scripts, `defaults write` for trackpad/keyboard settings, and keeping everything in a public git repo.                    |
| [i3wm for multilinguals](https://taras-sereda.github.io/blog/2022/i3-for-multilinguals/)                                                | How to add a second keyboard layout in i3wm via `setxkbmap`, force US layout before screen lock with `xkb-switch`, and show a language indicator in i3bar with a custom `i3status` wrapper.                             |
