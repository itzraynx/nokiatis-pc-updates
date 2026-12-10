#!/usr/bin/env bash
#
# ────────────────────────────────────────────────────────────────────────────
#  publish.sh — ship a desktop release into the public update channel.
#
#  Usage:   ./publish.sh <version>              e.g. ./publish.sh 3.2.0
#           NOKIATIS_OPTIONAL=1 ./publish.sh 3.2.1   # skippable release
#           ./publish.sh --no-legacy 3.3.0     # skip the legacy mirror
#
#  What it does (the whole README "maintainers" checklist, automated):
#    1. downloads the official packages from the desktop app repo's
#       release  v<version>  (authenticated — that repo is private)
#    2. renames them to the stable, version-free asset names the
#       one-liner and the in-app updater resolve
#       (nokiatis_x86_64.AppImage, nokiatis_amd64.deb, …)
#    3. creates the release  v<version>  in THIS repo (the update
#       channel every build polls) and uploads them
#    4. mirrors the same release to the LEGACY repo (nokiatis-linux),
#       because every build up to 3.1.x still polls that feed — without
#       the mirror, old installs would never see a new version
#    5. writes + uploads latest.txt (line 1 = version, then sha256 lines)
#       and SHA256SUMS (same hashes, standard sha256sum format) — the
#       in-app updater verifies its downloads against these
#
#  Update policy — releases are MANDATORY by default. The in-app updater
#  forces the update (the dialog cannot be dismissed). A release body
#  containing the marker `[optional]` is the single opt-out; set
#  NOKIATIS_OPTIONAL=1 to publish one deliberately (e.g. a beta you want
#  people to be able to skip).
#
#  Why this repo is the update feed: the desktop repo is private (the app
#  is closed source), so its GitHub API answers 404 to end users — every
#  in-app update check would silently fail. This repo is public and
#  carries binaries + checksums only; no app source lives here.
#
#  Requires: a GitHub token with repo access in $GH_TOKEN (or $GITHUB_TOKEN),
#  curl, sha256sum. Nothing is overwritten: an existing release tag aborts.
# ────────────────────────────────────────────────────────────────────────────
set -euo pipefail

ARGS=()
for a in "$@"; do
  case "$a" in
    --no-legacy) NO_LEGACY=1 ;;
    *) ARGS+=("$a") ;;
  esac
done
set -- "${ARGS[@]}"

VERSION="${1:?usage: ./publish.sh <version> (e.g. 3.2.0)}"
THIS_REPO="${NOKIATIS_THIS_REPO:-itzraynx/nokiatis-pc-updates}"
LEGACY_REPO="${NOKIATIS_LEGACY_REPO:-itzraynx/nokiatis-linux}"
DESKTOP_REPO="${NOKIATIS_DESKTOP_REPO:-itzraynx/nokiatis-muc-desktop}"
TOKEN="${GH_TOKEN:-${GITHUB_TOKEN:?need GH_TOKEN (or GITHUB_TOKEN) with repo access}}"

# stable name | source name (desktop repo, versioned) | required?
# Linux packages are what install.sh installs — they are mandatory.
# Windows/macOS builds are only consumed by the in-app updater; a release
# that skips them (say, a Linux-only hotfix) must still publish.
MAP=(
  "nokiatis_x86_64.AppImage|nokiatis_${VERSION}_x86_64.AppImage|required"
  "nokiatis_amd64.deb|nokiatis_${VERSION}_amd64.deb|required"
  "nokiatis_arm64.deb|nokiatis_${VERSION}_arm64.deb|required"
  "nokiatis_x86_64.rpm|nokiatis_${VERSION}_x86_64.rpm|required"
  "nokiatis_aarch64.rpm|nokiatis_${VERSION}_aarch64.rpm|required"
  "nokiatis_windows_x86_64_setup.exe|nokiatis_${VERSION}_windows-x86_64-setup.exe|optional"
  "nokiatis_windows_x86_64_portable.zip|nokiatis_${VERSION}_windows-x86_64-portable.zip|optional"
  "nokiatis_macos_arm64.zip|nokiatis_${VERSION}_macos-arm64.zip|optional"
)

api()  { curl -fsSL -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" "$@"; }
up()   { curl -fsSL -H "Authorization: Bearer $TOKEN" -H "Accept: application/octet-stream" "$@"; }
jqr()  { python3 -c "import json,sys;d=json.load(sys.stdin);print(d$1)"; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cd "$WORK"

echo "==> Source release: $DESKTOP_REPO v$VERSION"
# Private repos: github.com/.../releases/download/... answers 404 even
# with a token — only the API asset endpoint serves the bytes. Resolve
# every asset's API url by name, then pull it.
api "https://api.github.com/repos/$DESKTOP_REPO/releases/tags/v$VERSION" -o src_release.json
asset_api() { # asset_api <exact asset name> -> API url or empty
  python3 -c "
import json,sys
want=sys.argv[1]
for a in json.load(open('src_release.json')).get('assets',[]):
    if a['name']==want:
        print(a['url']); break" "$1"
}
for pair in "${MAP[@]}"; do
  stable="${pair%%|*}"; rest="${pair#*|}"; src="${rest%%|*}"; req="${rest##*|}"
  ASSET_API="$(asset_api "$src")"
  if [ -n "$ASSET_API" ] && up "$ASSET_API" -o "$stable"; then
    echo "    $src ✓"
  elif [ "$req" = "required" ]; then
    echo "Error: $src is missing from $DESKTOP_REPO v$VERSION — aborting (nothing was published)." >&2
    exit 1
  else
    echo "    $src absent — skipping (optional asset)"
    rm -f "$stable"
  fi
done

echo "==> SHA-256"
MANIFEST="$VERSION"
: > SHA256SUMS
for pair in "${MAP[@]}"; do
  stable="${pair%%|*}"
  [ -f "$stable" ] || continue
  sha="$(sha256sum "$stable" | cut -d' ' -f1)"
  MANIFEST="$MANIFEST
$sha  $stable"
  printf '%s  %s\n' "$sha" "$stable" >> SHA256SUMS
  echo "    $sha  $stable"
done
printf '%s\n' "$MANIFEST" > latest.txt

# Release notes. The [optional] marker is the app's ONLY opt-out from a
# forced update — default (no marker) means the update dialog cannot be
# dismissed. Never print the marker unless it was explicitly requested.
MARKER_LINE=""
if [ "${NOKIATIS_OPTIONAL:-0}" = "1" ]; then
  MARKER_LINE="[optional]
"
  echo "==> Publishing as an OPTIONAL (skippable) release"
else
  echo "==> Publishing as a MANDATORY release (default)"
fi

publish_to() { # publish_to <owner/repo>
  local REPO="$1"
  echo "==> Creating release v$VERSION in $REPO"
  if api "https://api.github.com/repos/$REPO/releases/tags/v$VERSION" \
      >/dev/null 2>&1; then
    echo "Error: v$VERSION already exists in $REPO — nothing was touched." >&2
    exit 1
  fi
  local NOTES="Nokiatis MUC $VERSION for PC (Windows / Linux / macOS).

${MARKER_LINE}Official packages built by the desktop CI, mirrored byte-identical.
The one-liner installs this version automatically:

    curl -fsSL https://raw.githubusercontent.com/$THIS_REPO/main/install.sh | bash

Updates are mandatory by default: the app forces the update on next launch
(Settings → About → Check for updates offers it immediately). Checksums:
latest.txt and SHA256SUMS (both attached)."
  local RELEASE_JSON RELEASE_ID
  RELEASE_JSON="$(printf '{"tag_name":"v%s","name":"v%s","body":%s}' \
    "$VERSION" "$VERSION" "$(python3 -c 'import json,sys;print(json.dumps(sys.argv[1]))' "$NOTES")")"
  RELEASE_ID="$(api -X POST -d "$RELEASE_JSON" \
    "https://api.github.com/repos/$REPO/releases" | jqr "['id']")"
  echo "    release id: $RELEASE_ID"

  echo "==> Uploading assets to $REPO"
  local upload_url="https://uploads.github.com/repos/$REPO/releases/$RELEASE_ID/assets"
  for pair in "${MAP[@]}"; do
    stable="${pair%%|*}"
    [ -f "$stable" ] || continue
    api -X POST -H "Content-Type: application/octet-stream" \
      --data-binary "@$stable" \
      "$upload_url?name=$stable" >/dev/null
    echo "    $stable ✓"
  done
  api -X POST -H "Content-Type: application/octet-stream" \
    --data-binary "@latest.txt" "$upload_url?name=latest.txt" >/dev/null
  api -X POST -H "Content-Type: application/octet-stream" \
    --data-binary "@SHA256SUMS" "$upload_url?name=SHA256SUMS" >/dev/null
  echo "    latest.txt ✓  SHA256SUMS ✓"
}

publish_to "$THIS_REPO"

if [ "${NO_LEGACY:-0}" != "1" ]; then
  publish_to "$LEGACY_REPO"
  echo ""
  echo "Mirrored to $LEGACY_REPO (builds up to 3.1.x poll that feed)."
fi

echo ""
echo "Done — the one-liner now installs $VERSION everywhere, in-app"
echo "updaters offer it on every platform, and it is enforced as a"
echo "mandatory update (unless NOKIATIS_OPTIONAL=1 was set)."
echo "Verify: curl -fsSL https://github.com/$THIS_REPO/releases/latest/download/latest.txt"
