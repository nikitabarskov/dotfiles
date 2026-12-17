#!/usr/bin/env bash
# Remove TokenSave registrations, instructions, installations, and indexes.
set -Eeuo pipefail
trap 'printf "TokenSave cleanup failed at line %s. Resolve the error above and rerun.\n" "$LINENO" >&2' ERR

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
mise_data=${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}
mise_cache=${MISE_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/mise}
opencode_dir=${XDG_CONFIG_HOME:-$HOME/.config}/opencode
cargo_home=${CARGO_HOME:-$HOME/.cargo}
repository=https://github.com/aovestdipaperino/tokensave
mise_name=cargo-https-github-com-aovestdipaperino-tokensave

if (($# == 0)); then
  set -- "$PWD"
  for root in "$HOME/personal" "$HOME/gh"; do
    if [[ -d $root ]]; then set -- "$@" "$root"; fi
  done
fi
python3 "$script_dir/clean-agent-config.py" tokensave "$@"

if [[ -n $(mise ls --installed "cargo:$repository") ]]; then
  mise uninstall --all "cargo:$repository"
fi
rm -rf -- "$mise_data/installs/$mise_name" "$mise_data/downloads/$mise_name" \
  "$mise_cache/${mise_name:?}" "$HOME/.tokensave" \
  "$cargo_home"/git/{db,checkouts}/tokensave-*
rm -f -- "$opencode_dir/tokensave.md"
mise reshim

if command -v tokensave >/dev/null ||
  [[ -e $HOME/.tokensave || -e $opencode_dir/tokensave.md ||
    -e $mise_data/installs/$mise_name || -e $mise_data/downloads/$mise_name ]]; then
  printf 'TokenSave is still present. Check your PATH and installation directories.\n' >&2
  exit 1
fi
printf 'Verified TokenSave removal.\n'
