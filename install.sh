#!/usr/bin/env bash

set -euo pipefail

dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
XDG_CONFIG_HOME="${HOME}/.config"

fail() {
  echo "error: $*" >&2
  exit 1
}

# Link source to target. A real file or directory at target is moved aside,
# never deleted.
link() {
  local source="$1"
  local target="$2"
  local backup

  [[ -e "$source" ]] || fail "missing ${source}. Check the dotfiles checkout."
  if [[ -e "$target" && ! -L "$target" ]]; then
    backup="${target}.backup.$(date +%Y%m%d%H%M%S)"
    mv -v "$target" "$backup"
  fi
  ln -fnsv "$source" "$target"
}

echo "Installing dotfiles from ${dir} to ${HOME}"

link "${dir}/.aliases" "${HOME}/.aliases"
link "${dir}/.environment" "${HOME}/.environment"
link "${dir}/.zshrc" "${HOME}/.zshrc"
link "${dir}/.zshenv" "${HOME}/.zshenv"
mkdir -p "${XDG_CONFIG_HOME}/shell"
link "${dir}/.config/shell/agent-env.sh" "${XDG_CONFIG_HOME}/shell/agent-env.sh"

link "${dir}/.gitconfig" "${HOME}/.gitconfig"
link "${dir}/.config/git" "${XDG_CONFIG_HOME}/git"
mkdir -p "${XDG_CONFIG_HOME}/worktrunk"
link "${dir}/.config/worktrunk/config.toml" "${XDG_CONFIG_HOME}/worktrunk/config.toml"

mkdir -p "${XDG_CONFIG_HOME}/zed"
link "${dir}/.config/zed/settings.json" "${XDG_CONFIG_HOME}/zed/settings.json"
link "${dir}/.config/zed/themes" "${XDG_CONFIG_HOME}/zed/themes"
link "${dir}/.config/alacritty" "${XDG_CONFIG_HOME}/alacritty"
if [[ ! -f "${dir}/.config/alacritty/theme.toml" ]]; then
  cp "${dir}/.config/alacritty/themes/alabaster.toml" "${dir}/.config/alacritty/theme.toml"
fi
link "${dir}/.config/ghostty" "${XDG_CONFIG_HOME}/ghostty"
link "${dir}/.config/lazygit" "${XDG_CONFIG_HOME}/lazygit"
link "${dir}/.config/gh" "${XDG_CONFIG_HOME}/gh"
link "${dir}/.profile" "${HOME}/.profile"
link "${dir}/.config/helix" "${XDG_CONFIG_HOME}/helix"
link "${dir}/.config/mise" "${XDG_CONFIG_HOME}/mise"
link "${dir}/.config/just" "${XDG_CONFIG_HOME}/just"
mkdir -p "${HOME}/.cargo"
link "${dir}/.config/cargo/config.toml" "${HOME}/.cargo/config.toml"
mkdir -p "${XDG_CONFIG_HOME}/tmux"
link "${dir}/.config/tmux/tmux.conf" "${XDG_CONFIG_HOME}/tmux/tmux.conf"

# AI agent global instructions (shared across Claude Code, OpenCode, Codex)
mkdir -p "${HOME}/.claude" "${XDG_CONFIG_HOME}/opencode" "${HOME}/.codex"
link "${dir}/.config/agents/AGENTS.md" "${HOME}/.claude/CLAUDE.md"
link "${dir}/.config/agents/AGENTS.md" "${XDG_CONFIG_HOME}/opencode/AGENTS.md"
link "${dir}/.config/agents/AGENTS.md" "${HOME}/.codex/AGENTS.md"
# AI agent tool configs
link "${dir}/.config/.claude/settings.json" "${HOME}/.claude/settings.json"
link "${dir}/.config/.opencode/opencode.jsonc" "${XDG_CONFIG_HOME}/opencode/opencode.jsonc"
link "${dir}/.config/.codex/config.toml" "${HOME}/.codex/config.toml"

if [[ $OSTYPE == "linux-gnu"* ]]; then
  echo "Configure HiDPI on Linux"
  link "${dir}/.xprofile" "${HOME}/.xprofile"
  link "${dir}/.Xresources" "${HOME}/.Xresources"
  echo "Detected Linux - configuring i3"
  mkdir -p "${XDG_CONFIG_HOME}/i3"
  link "${dir}/.config/i3/config" "${XDG_CONFIG_HOME}/i3/config"
  mkdir -p "${XDG_CONFIG_HOME}/i3status-rust"
  link "${dir}/.config/i3status-rust/config.toml" "${XDG_CONFIG_HOME}/i3status-rust/config"
  mkdir -p "${XDG_CONFIG_HOME}/gtk-3.0"
  link "${dir}/.config/gtk-3.0/settings.ini" "${XDG_CONFIG_HOME}/gtk-3.0/settings.ini"
  mkdir -p "${XDG_CONFIG_HOME}/homebrew"
  link "${dir}/.config/homebrew/linux.Brewfile" "${XDG_CONFIG_HOME}/homebrew/Brewfile"
fi

if [[ "$OSTYPE" == "darwin"* ]]; then
  echo "Detected macOS - configure Aerospace"
  mkdir -p "${XDG_CONFIG_HOME}/aerospace"
  link "${dir}/.config/aerospace/aerospace.toml" "${XDG_CONFIG_HOME}/aerospace/aerospace.toml"
  echo "Detected macOS - configuring 1Password SSH signing path"
  if [[ ! -d "/opt/1Password" ]]; then
    sudo mkdir -p /opt/1Password
    sudo chown "$(id -u):$(id -g)" /opt/1Password
  fi
  if [[ ! -e "/opt/1Password/op-ssh-sign" ]]; then
    ln -fsv "/Applications/1Password.app/Contents/MacOS/op-ssh-sign" "/opt/1Password/op-ssh-sign"
  fi
  echo "Syncing Brewfile"
  mkdir -p "${XDG_CONFIG_HOME}/homebrew"
  link "${dir}/.config/homebrew/darwin.Brewfile" "${XDG_CONFIG_HOME}/homebrew/Brewfile"
fi

# Personal agent skills from github.com/nikitabarskov/skills.
if command -v skills >/dev/null 2>&1; then
  DISABLE_TELEMETRY=1 skills add nikitabarskov/skills --global \
    -a claude-code -a codex -a opencode --skill '*' --yes
else
  echo "skills CLI not found: run 'mise install', then re-run install.sh"
fi

# MCP servers for Claude Code (user scope, stored in ~/.claude.json)
command -v claude >/dev/null 2>&1 ||
  fail "claude CLI not found. Install Claude Code, then re-run install.sh."

claude_mcp_replace() {
  local name="$1"
  shift

  if claude mcp get "$name" >/dev/null 2>&1; then
    claude mcp remove "$name"
  fi

  claude mcp add --scope user --transport stdio "$name" -- "$@" ||
    fail "could not add the '$name' MCP server. Re-run install.sh to add it again."
}

claude_mcp_replace fff fff-mcp
claude_mcp_replace sem sem-mcp
claude_mcp_replace inspect inspect-mcp
claude_mcp_replace weave weave-mcp
