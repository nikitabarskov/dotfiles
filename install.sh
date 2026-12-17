#!/usr/bin/env bash

dir=$(pwd)
XDG_CONFIG_HOME="${HOME}/.config"

echo "Installing dotfiles from ${dir} to ${HOME}"

ln -fsv "${dir}/.aliases" "${HOME}/.aliases"
ln -fsv "${dir}/.environment" "${HOME}/.environment"
ln -fsv "${dir}/.zshrc" "${HOME}/.zshrc"
ln -fsv "${dir}/.zshenv" "${HOME}/.zshenv"
mkdir -p "${XDG_CONFIG_HOME}/shell"
ln -fsv "${dir}/.config/shell/agent-env.sh" "${XDG_CONFIG_HOME}/shell/agent-env.sh"

ln -fsv "${dir}/.gitconfig" "${HOME}/.gitconfig"
[ -e "${XDG_CONFIG_HOME}/git" ] && rm -rf "${XDG_CONFIG_HOME}/git"
ln -fsv "${dir}/.config/git" "${XDG_CONFIG_HOME}/git"
mkdir -p "${HOME}/.local/bin"
ln -fsv "${dir}/scripts/sem-diff-wrapper" "${HOME}/.local/bin/sem-diff-wrapper"

mkdir -p "${XDG_CONFIG_HOME}/zed" &&
  ln -fsv "${dir}/.config/zed/settings.json" "${XDG_CONFIG_HOME}/zed/settings.json" &&
  ln -fsv "${dir}/.config/zed/themes" "${XDG_CONFIG_HOME}/zed/"
[ -e "${XDG_CONFIG_HOME}/alacritty" ] && rm -rf "${XDG_CONFIG_HOME}/alacritty"
ln -fsv "${dir}/.config/alacritty" "${XDG_CONFIG_HOME}/alacritty"
[ ! -f "${dir}/.config/alacritty/theme.toml" ] &&
  cp "${dir}/.config/alacritty/themes/alabaster.toml" "${dir}/.config/alacritty/theme.toml"
[ -e "${XDG_CONFIG_HOME}/ghostty" ] && rm -rf "${XDG_CONFIG_HOME}/ghostty"
ln -fsv "${dir}/.config/ghostty" "${XDG_CONFIG_HOME}/ghostty"
[ -e "${XDG_CONFIG_HOME}/lazygit" ] && rm -rf "${XDG_CONFIG_HOME}/lazygit"
ln -fsv "${dir}/.config/lazygit" "${XDG_CONFIG_HOME}/lazygit"
[ -e "${XDG_CONFIG_HOME}/gh" ] && rm -rf "${XDG_CONFIG_HOME}/gh"
ln -fsv "${dir}/.config/gh" "${XDG_CONFIG_HOME}/gh"
ln -fsv "${dir}/.profile" "${HOME}/.profile"
[ -e "${XDG_CONFIG_HOME}/helix" ] && rm -rf "${XDG_CONFIG_HOME}/helix"
ln -fsv "${dir}/.config/helix" "${XDG_CONFIG_HOME}/helix"
[ -e "${XDG_CONFIG_HOME}/mise" ] && rm -rf "${XDG_CONFIG_HOME}/mise"
ln -fsv "${dir}/.config/mise" "${XDG_CONFIG_HOME}/mise"
[ -e "${XDG_CONFIG_HOME}/just" ] && rm -rf "${XDG_CONFIG_HOME}/just"
ln -fsv "${dir}/.config/just" "${XDG_CONFIG_HOME}/just"
mkdir -p "${HOME}/.cargo"
ln -fsv "${dir}/.config/cargo/config.toml" "${HOME}/.cargo/config.toml"
ln -fsv "${dir}/.config/tmux/tmux.conf" "${XDG_CONFIG_HOME}/tmux/tmux.conf"

# AI agent global instructions (shared across Claude Code, OpenCode, Codex)
mkdir -p "${HOME}/.claude" "${XDG_CONFIG_HOME}/opencode" "${HOME}/.codex"
ln -fsv "${dir}/.config/agents/AGENTS.md" "${HOME}/.claude/CLAUDE.md"
ln -fsv "${dir}/.config/agents/AGENTS.md" "${XDG_CONFIG_HOME}/opencode/AGENTS.md"
ln -fsv "${dir}/.config/agents/AGENTS.md" "${HOME}/.codex/AGENTS.md"
# AI agent tool configs
ln -fsv "${dir}/.config/.claude/settings.json" "${HOME}/.claude/settings.json"

# Personal agent skills from github.com/nikitabarskov/skills.
# Earlier versions linked these two folders into this repository.
[ -L "${HOME}/.agents" ] && rm "${HOME}/.agents"
[ -L "${HOME}/.claude/skills" ] && rm "${HOME}/.claude/skills"
if command -v skills >/dev/null 2>&1; then
  DISABLE_TELEMETRY=1 skills add nikitabarskov/skills --global \
    -a claude-code -a codex -a opencode --skill '*' --yes || exit 1
else
  echo "skills CLI not found: run 'mise install', then re-run install.sh"
fi

# MCP servers for Claude Code (user scope, stored in ~/.claude.json)
claude_mcp_replace() {
  local name="$1"
  shift

  if claude mcp get "$name" >/dev/null 2>&1; then
    claude mcp remove "$name"
  fi

  claude mcp add --scope user --transport stdio "$name" -- "$@"
}

claude_mcp_replace fff fff-mcp
claude_mcp_replace sem sem-mcp
claude_mcp_replace inspect inspect-mcp
claude_mcp_replace weave weave-mcp
ln -fsv "${dir}/.config/.opencode/opencode.jsonc" "${XDG_CONFIG_HOME}/opencode/opencode.jsonc"
ln -fsv "${dir}/.config/.codex/config.toml" "${HOME}/.codex/config.toml"

if [[ $OSTYPE == "linux-gnu"* ]]; then
  echo "Configure HiDPI on Linux"
  ln -fsv "$(pwd)/.xprofile" "${HOME}/.xprofile"
  ln -fsv "$(pwd)/.Xresources" "${HOME}/.Xresources"
  echo "Detected Linux - configuring i3"
  mkdir -p "${XDG_CONFIG_HOME}/i3" &&
    ln -fsv "${dir}/.config/i3/config" "${XDG_CONFIG_HOME}/i3/config"
  [ ! -e "${XDG_CONFIG_HOME}/homebrew" ] && mkdir -p "${XDG_CONFIG_HOME}/homebrew"
  mkdir -p "${XDG_CONFIG_HOME}/i3status-rust" &&
    ln -fsv "${dir}/.config/i3status-rust/config.toml" "${XDG_CONFIG_HOME}/i3status-rust/config"
  mkdir -p "${XDG_CONFIG_HOME}/gtk-3.0"
  ln -fsv "${dir}/.config/gtk-3.0/settings.ini" "${XDG_CONFIG_HOME}/gtk-3.0/settings.ini"
  ln -fsv "${dir}/.config/homebrew/linux.Brewfile" "${XDG_CONFIG_HOME}/homebrew/Brewfile"
fi

# Matt Pocock skills for installed agent CLIs
if command -v codex >/dev/null 2>&1; then
  codex plugin marketplace add mattpocock/skills &&
    codex plugin add mattpocock-skills@mattpocock || exit 1
fi

if command -v claude >/dev/null 2>&1; then
  claude plugin install mattpocock-skills@claude-plugins-official --scope user || exit 1
fi

# Configure 1Password SSH signing path based on OS
if [[ "$OSTYPE" == "darwin"* ]]; then
  echo "Detected macOS - configure Aerospace"
  [ ! -e "${XDG_CONFIG_HOME}/aerospace" ] && mkdir -p "${XDG_CONFIG_HOME}/aerospace"
  ln -fsv "${dir}/.config/aerospace/aerospace.toml" "${XDG_CONFIG_HOME}/aerospace/aerospace.toml"
  echo "Detected macOS - configuring 1Password SSH signing path"
  [ -d "/opt/1Password" ] && sudo mkdir -p /opt/1Password && sudo chown "$(id -u):$(id -g)" /opt/1Password
  [ ! -e "/opt/1Password/op-ssh-sign" ] && ln -fsv "/Applications/1Password.app/Contents/MacOS/op-ssh-sign" "/opt/1Password/op-ssh-sign"
  echo "Syncing Brewfile"
  [ ! -e "${XDG_CONFIG_HOME}/homebrew" ] && mkdir -p "${XDG_CONFIG_HOME}/homebrew"
  ln -fsv "${dir}/.config/homebrew/darwin.Brewfile" "${XDG_CONFIG_HOME}/homebrew/Brewfile"
fi
