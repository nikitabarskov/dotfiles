#!/usr/bin/env bash
# Remove Headroom, its managed agent integrations, and its dedicated local data.
set -Eeuo pipefail
trap 'printf "Headroom cleanup failed at line %s. Resolve the error above and rerun.\n" "$LINENO" >&2' ERR

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mise_data=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
mise_cache=${MISE_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/mise}
headroom_state=$HOME/.headroom
codex_dir=${CODEX_HOME:-$HOME/.codex}
opencode_dir=${XDG_CONFIG_HOME:-$HOME/.config}/opencode
headroom=$mise_data/installs/pipx-headroom-ai/latest/bin/headroom
if [[ ! -x $headroom ]]; then
  headroom=$(command -v headroom || true)
fi

if (($# == 0)); then
  set -- "$PWD"
  for root in "$HOME/personal" "$HOME/gh"; do
    if [[ -d $root ]]; then set -- "$@" "$root"; fi
  done
fi
marker='headroom-wrap-selfheal|"ANTHROPIC(_FOUNDRY|_VERTEX)?_BASE_URL"[[:space:]]*:[[:space:]]*"http://(localhost|127\.0\.0\.1):8787'
scan_claude() {
  local status=0
  rg --hidden --no-ignore -l -g '**/.claude/settings.local.json' \
    -g '!**/.git/**' -g '!**/node_modules/**' -g '!**/.venv/**' "$marker" "$@" || status=$?
  if ((status > 1)); then return "$status"; fi
}

if [[ -n $headroom ]]; then
  for manifest in "$headroom_state"/deploy/*/manifest.json; do
    [[ -f $manifest ]] || continue
    profile=${manifest%/manifest.json}
    "$headroom" install remove --profile "${profile##*/}"
  done

  # Stale pre-wrap snapshots can overwrite edits made after wrapping.
  rm -f -- "$codex_dir/config.toml.headroom-backup" \
    "$opencode_dir/opencode.json.headroom-backup" "$opencode_dir/opencode.jsonc.headroom-backup"
  "$headroom" unwrap codex
  "$headroom" unwrap opencode
  "$headroom" mcp uninstall

  settings=$(scan_claude "$@")
  while IFS= read -r path; do
    [[ -n $path ]] || continue
    (cd "${path%/.claude/settings.local.json}" && "$headroom" unwrap claude)
  done <<<"$settings"
  ledger=$headroom_state/mcp_installs.json
  if [[ -f $ledger ]]; then
    projects=$(python3 - "$ledger" <<'PYTHON'
import json
import sys

with open(sys.argv[1]) as ledger:
    installs = json.load(ledger)["agents"].get("claude", {})
for project in sorted({key.split(":", 2)[2] for key in installs if ":local:" in key}):
    print(project)
PYTHON
    )
    while IFS= read -r project; do
      [[ -n $project && -d $project ]] || continue
      (cd "$project" && "$headroom" unwrap claude)
    done <<<"$projects"
  fi
  "$headroom" unwrap claude
fi

python3 "$script_dir/clean-agent-config.py" headroom "$@"

for package in headroom-ai serena-agent; do
  tool="pipx:$package"
  if [[ -n $(mise ls --installed "$tool") ]]; then
    mise uninstall --all "$tool"
  fi
  rm -rf -- "$mise_data/installs/pipx-$package" \
    "$mise_data/downloads/pipx-$package" "$mise_cache/pipx-$package"
  if command -v uv >/dev/null; then
    uv cache clean "$package"
    # uv can leave unindexed wheel archives after removing its cache entries.
    uv_cache=$(uv cache dir)
    for metadata in "$uv_cache"/archive-v*/*/"${package//-/_}"-*.dist-info; do
      [[ -d $metadata ]] || continue
      rm -rf -- "${metadata%/*}"
    done
  fi
done
mise reshim
rm -f -- "$opencode_dir/opencode.json.headroom-managed.json" \
  "$opencode_dir/opencode.jsonc.headroom-managed.json"
rm -rf -- "$headroom_state" "$HOME/.serena"
rm -f -- "$codex_dir/config.toml.headroom-backup" \
  "$opencode_dir/opencode.json.headroom-backup" "$opencode_dir/opencode.jsonc.headroom-backup"

remaining=$(scan_claude "$@")
if [[ -n $remaining ]]; then
  printf 'Headroom settings remain in:\n%s\n' "$remaining" >&2
  exit 1
fi
if command -v headroom >/dev/null || command -v headroom-cache-ttl >/dev/null ||
  command -v serena >/dev/null || command -v serena-agent >/dev/null ||
  [[ -e $headroom_state || -e $HOME/.serena || -e $mise_data/installs/pipx-headroom-ai ||
    -e $mise_data/installs/pipx-serena-agent ||
    -n $(mise ls --installed pipx:headroom-ai) ||
    -n $(mise ls --installed pipx:serena-agent) ]]; then
  printf 'Headroom or its mise-managed Serena installation is still present.\n' >&2
  exit 1
fi
if [[ $(uname -s) == Darwin ]] &&
  { [[ -e $HOME/Library/LaunchAgents/com.headroom.default.plist ]] ||
    launchctl print "gui/$(id -u)/com.headroom.default" >/dev/null 2>&1; }; then
  printf 'The Headroom LaunchAgent is still present.\n' >&2
  exit 1
fi
printf 'Verified Headroom removal.\n'
