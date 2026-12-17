#!/usr/bin/env bash
# Remove what is left from the time personal skills lived in this repository
# (.agents/skills). They now live in github.com/nikitabarskov/skills.
# Works on macOS and Linux. Safe to run more than once.
set -euo pipefail

dotfiles_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly dotfiles_dir
readonly legacy_dir="${dotfiles_dir}/.agents"
readonly legacy_links=("${HOME}/.agents" "${HOME}/.claude/skills")

remove_legacy_link() {
  local link="$1"
  [ -L "${link}" ] || return 0

  local target
  target="$(readlink "${link}")"
  case "${target}" in
  "${legacy_dir}" | "${legacy_dir}"/*)
    rm "${link}"
    echo "Removed symlink ${link} -> ${target}"
    ;;
  *)
    echo "Kept ${link}: it points to ${target}, not to ${legacy_dir}"
    ;;
  esac
}

remove_legacy_dir() {
  [ -d "${legacy_dir}" ] || return 0

  if [ -n "$(git -C "${dotfiles_dir}" ls-files -- .agents)" ]; then
    echo "Stopped: git still tracks files in ${legacy_dir}." >&2
    echo "Pull the latest dotfiles, then run this script again." >&2
    exit 1
  fi

  rm -rf "${legacy_dir}"
  echo "Removed ${legacy_dir}"
}

for link in "${legacy_links[@]}"; do
  remove_legacy_link "${link}"
done
remove_legacy_dir
