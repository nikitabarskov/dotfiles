#!/usr/bin/env bash
# Install or update Zen Browser from the official GitHub release tarball.
# Per-user install, so Zen's built-in updater can write to it. No root needed.
#
# Integrity checks, in order:
#   1. GitHub build attestation (gh attestation verify). Strong: proves the
#      file was built by the zen-browser/desktop repository. If an attestation
#      exists for the file and does not verify, the script stops.
#   2. Fallback, only when no attestation exists for the file: the SHA-256
#      digest GitHub stores for the release asset. Weak: detects corruption,
#      but not a compromised release. The script prints a warning when it uses
#      this.
#
# Usage: install-zen.sh [tag]     (default: latest release)

set -euo pipefail

readonly REPOSITORY="zen-browser/desktop"
readonly INSTALL_ROOT="$HOME/.tarball-installations"
readonly INSTALL_DIRECTORY="$INSTALL_ROOT/zen"
readonly BIN_DIRECTORY="$HOME/.local/bin"
readonly APPLICATIONS_DIRECTORY="$HOME/.local/share/applications"
readonly DESKTOP_FILE="$APPLICATIONS_DIRECTORY/zen.desktop"
readonly MIME_APPS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/mimeapps.list"
# An older manual, root-owned install that cannot update itself.
readonly LEGACY_DIRECTORY="/opt/zen"
readonly LEGACY_LINK="/usr/local/bin/zen"

fail() {
  echo "error: $*" >&2
  exit 1
}

require_command() {
  command -v "$1" >/dev/null || fail "'$1' is required. Install it and run again."
}

# Succeeds if GitHub has at least one attestation for the digest, fails if it
# has none, and stops the script if the lookup itself fails.
has_attestation() {
  local response
  if response="$(gh api "repos/$REPOSITORY/attestations/$1" --jq '.attestations | length' 2>&1)"; then
    [[ "$response" -gt 0 ]]
    return
  fi
  [[ "$response" == *"HTTP 404"* ]] && return 1
  fail "could not look up build attestations: $response"
}

# Replace desktop entries that start the legacy install with DESKTOP_FILE in
# MIME_APPS_FILE, delete those entries, and tell the user how to delete the
# legacy install, which needs root. Only the legacy entry's own associations
# change; other default apps stay as they are.
replace_legacy_install() {
  local entry name
  [[ -f "$DESKTOP_FILE" ]] || return 0
  for entry in "$APPLICATIONS_DIRECTORY"/*.desktop; do
    [[ -f "$entry" && "$entry" != "$DESKTOP_FILE" ]] || continue
    grep -qF "Exec=$LEGACY_DIRECTORY/" "$entry" || continue
    name="${entry##*/}"
    if [[ -f "$MIME_APPS_FILE" ]]; then
      sed -i --follow-symlinks "s/\([=;]\)${name//./\\.}\(;\|$\)/\1${DESKTOP_FILE##*/}\2/g" "$MIME_APPS_FILE"
    fi
    rm -- "$entry"
    echo "Replaced $name with ${DESKTOP_FILE##*/} in default apps and deleted it."
  done
  if [[ -d "$LEGACY_DIRECTORY" || "$(readlink "$LEGACY_LINK" || true)" == "$LEGACY_DIRECTORY/"* ]]; then
    echo "WARNING: an old root-owned Zen is still in $LEGACY_DIRECTORY. Delete it with:" >&2
    echo "  sudo rm -rf $LEGACY_DIRECTORY $LEGACY_LINK" >&2
  fi
}

[[ "$(uname)" == "Linux" ]] || fail "this script supports Linux only."

case "$(uname -m)" in
x86_64) architecture="x86_64" ;;
aarch64 | arm64) architecture="aarch64" ;;
*) fail "unsupported architecture: $(uname -m)" ;;
esac

require_command gh
require_command sha256sum
require_command tar
gh auth status >/dev/null 2>&1 || fail "run 'gh auth login' first."

readonly ASSET_NAME="zen.linux-$architecture.tar.xz"

if [[ $# -ge 1 ]]; then
  tag="$1"
else
  tag="$(gh release view --repo "$REPOSITORY" --json tagName --jq .tagName)"
fi
echo "Target release: $tag"

# Zen's updater rewrites application.ini, so it stays current after
# in-place updates. Its Version field uses the release tag format.
installed_version_file="$INSTALL_DIRECTORY/application.ini"
if [[ -f "$installed_version_file" ]] &&
  grep -qxF "Version=$tag" "$installed_version_file"; then
  echo "Already at $tag."
  replace_legacy_install
  exit 0
fi

if pgrep -f "$INSTALL_DIRECTORY/" >/dev/null; then
  fail "Zen is running. Close it and run again."
fi

# Stage under INSTALL_ROOT, on the same filesystem as the install, so the
# final swap is a rename and the download does not fill a tmpfs /tmp.
mkdir -p "$INSTALL_ROOT" "$BIN_DIRECTORY" "$APPLICATIONS_DIRECTORY"
work_directory="$(mktemp -d "$INSTALL_ROOT/.zen-install.XXXXXXXXXX")"
previous_directory="$work_directory/previous"

# If the script stops between moving the old install aside and moving the new
# one in, put the old install back before deleting the work directory.
cleanup() {
  if [[ ! -d "$INSTALL_DIRECTORY" && -d "$previous_directory" ]]; then
    mv "$previous_directory" "$INSTALL_DIRECTORY"
    echo "Restored the previous install." >&2
  fi
  rm -rf "$work_directory"
}
trap cleanup EXIT

echo "Downloading $ASSET_NAME"
gh release download "$tag" --repo "$REPOSITORY" --pattern "$ASSET_NAME" --dir "$work_directory"
tarball="$work_directory/$ASSET_NAME"

echo "Verifying integrity"
actual_digest="sha256:$(sha256sum "$tarball" | cut -d' ' -f1)"
if has_attestation "$actual_digest"; then
  gh attestation verify "$tarball" --repo "$REPOSITORY" ||
    fail "build attestation did not verify. Nothing was installed."
  echo "OK: build attestation verified."
else
  echo "WARNING: GitHub has no build attestation for $ASSET_NAME." >&2
  echo "WARNING: falling back to the GitHub asset digest (weaker check)." >&2
  expected_digest="$(gh release view "$tag" --repo "$REPOSITORY" --json assets \
    --jq ".assets[] | select(.name == \"$ASSET_NAME\") | .digest")"
  [[ "$expected_digest" == sha256:* ]] || fail "GitHub has no SHA-256 digest for $ASSET_NAME."
  [[ "$actual_digest" == "$expected_digest" ]] ||
    fail "digest mismatch. expected $expected_digest, got $actual_digest. Nothing was installed."
  echo "OK: SHA-256 digest matches GitHub's record."
fi

echo "Extracting"
extract_directory="$work_directory/extract"
mkdir "$extract_directory"
tar -xJf "$tarball" -C "$extract_directory"
[[ -x "$extract_directory/zen/zen" ]] || fail "unexpected archive layout. Nothing was installed."

echo "Installing to $INSTALL_DIRECTORY"
if [[ -d "$INSTALL_DIRECTORY" ]]; then
  mv "$INSTALL_DIRECTORY" "$previous_directory"
fi
mv "$extract_directory/zen" "$INSTALL_DIRECTORY"

cat >"$BIN_DIRECTORY/zen" <<EOF
#!/usr/bin/env bash
exec "$INSTALL_DIRECTORY/zen" "\$@"
EOF
chmod u+x "$BIN_DIRECTORY/zen"

cat >"$DESKTOP_FILE" <<EOF
[Desktop Entry]
Name=Zen Browser
Comment=Experience tranquillity while browsing the web without people tracking you!
Keywords=web;browser;internet
Exec=$INSTALL_DIRECTORY/zen %u
Icon=$INSTALL_DIRECTORY/browser/chrome/icons/default/default128.png
Terminal=false
StartupNotify=true
StartupWMClass=zen
Type=Application
MimeType=text/html;text/xml;application/xhtml+xml;application/vnd.mozilla.xul+xml;text/mml;x-scheme-handler/http;x-scheme-handler/https;
Categories=Network;WebBrowser;
Actions=new-window;new-blank-window;new-private-window;profile-manager-window;

[Desktop Action new-window]
Name=Open a New Window
Exec=$INSTALL_DIRECTORY/zen --new-window %u

[Desktop Action new-blank-window]
Name=Open a New Blank Window
Exec=$INSTALL_DIRECTORY/zen --blank-window %u

[Desktop Action new-private-window]
Name=Open a New Private Window
Exec=$INSTALL_DIRECTORY/zen --private-window %u

[Desktop Action profile-manager-window]
Name=Open the Profile Manager
Exec=$INSTALL_DIRECTORY/zen --ProfileManager
EOF

if command -v update-desktop-database >/dev/null; then
  update-desktop-database "$APPLICATIONS_DIRECTORY"
fi

replace_legacy_install
echo "Installed Zen $tag."
