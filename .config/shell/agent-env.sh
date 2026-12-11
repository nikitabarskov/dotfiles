# shellcheck shell=sh
# Shared shell bootstrap for agent-spawned shells (Claude Code / Codex Bash
# tools) that skip the normal interactive .zshrc/.bashrc — sourced by
# ~/.zshenv (every zsh invocation, including non-interactive `-c`) and via
# BASH_ENV (every non-interactive bash invocation). Without this, those
# shells inherit a one-time PATH snapshot that goes stale as soon as a new
# mise tool is installed.

case "$-" in
*i*) ;;
*)
  add_path() {
    [ -d "$1" ] || return
    case ":$PATH:" in
    *":$1:"*) ;;
    *) PATH="$1:$PATH" ;;
    esac
  }

  add_path "$HOME/.local/bin"
  add_path "$HOME/.local/share/mise/shims"

  # Mise shims resolve installed tools dynamically. Avoid traversing every
  # installation directory whenever a non-interactive Bash process starts.
  export PATH
  unset -f add_path
  ;;
esac

if [ -n "${ZSH_VERSION:-}" ]; then
  # shellcheck disable=SC2034,SC3044
  typeset -U path PATH
fi
