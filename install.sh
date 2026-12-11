#!/usr/bin/env bash
#
# ────────────────────────────────────────────────────────────────────────────
#  Nokiatis MUC for Linux — the one-line installer (Sync v3)
#
#      curl -fsSL https://raw.githubusercontent.com/itzraynx/nokiatis-pc-updates/main/install.sh | bash
#
#  Detects your distro and CPU, downloads the matching official package
#  from this repository's releases, verifies its SHA-256, and installs it:
#
#    CachyOS / Arch / Manjaro / EndeavourOS … AppImage → ~/.local/bin + app
#                          menu (installs fuse2 via pacman if missing, so the
#                          AppImage mounts instead of extracting every launch)
#    Ubuntu / Debian / Mint / Pop!_OS …… apt    → .deb  (system install)
#    Fedora / Nobara / RHEL / Rocky …… dnf     → .rpm  (system install)
#    openSUSE ………………………………………… zypper  → .rpm  (system install)
#    ARM boards (aarch64) …………………… .deb / .rpm (the AppImage is x64-only)
#
#  Re-run the same command later to upgrade to the newest release.
#  Uninstall:  curl -fsSL https://raw.githubusercontent.com/itzraynx/nokiatis-pc-updates/main/install.sh | bash -s -- --uninstall
#
#  macOS / Windows: this script is Linux-only. Grab a build manually from
#  https://github.com/itzraynx/nokiatis-pc-updates/releases
#
#  Overrides (rarely needed):
#    NOKIATIS_PKG=deb|rpm|appimage   force a package flavour
#    NOKIATIS_TEST_OS_RELEASE=<file> pretend /etc/os-release is <file> (tests)
#    NOKIATIS_VERSION=<version>      pin to a version, e.g. 3.2.1 (see --pin)
#    NOKIATIS_CHANNEL=stable|beta    default channel (see --channel)
#
#  Fail-open guarantee: an installer error never deletes or corrupts an
#  existing install. Downloads go to a temp dir, the SHA-256 is verified
#  BEFORE anything is installed, and the AppImage is swapped in with one
#  atomic rename. A checksum failure aborts with no partial install.
#
#  Nokiatis MUC is a closed-source app by itzraynx & the Nokiatis team.
#    This repository is its official update channel (binaries + checksums).
#    github.com/itzraynx/nokiatis-muc          (Android app)
#  Audio engine media_kit (libmpv) · Lyrics LRCLIB · Extraction NewPipe ·
#  InnerTube fast path Limusic · UI fluent_ui — full credits at the end.
# ────────────────────────────────────────────────────────────────────────────
set -euo pipefail

INSTALLER_VERSION="3.0.0"

REPO="itzraynx/nokiatis-pc-updates"
REPO_URL="https://github.com/$REPO"
SCRIPT_URL="https://raw.githubusercontent.com/$REPO/main/install.sh"
DL_BASE="https://github.com/$REPO/releases/latest/download"
DESKTOP_REPO="https://github.com/itzraynx/nokiatis-pc-updates"
APP_ID="com.nokiatis.nokiatis_muc_desktop"

green()  { printf '\033[1;32m==>\033[0m %s\n' "$1"; }
yellow() { printf '\033[1;33m    -\033[0m %s\n' "$1"; }
red()    { printf '\033[1;31mError:\033[0m %s\n' "$1" >&2; }

# fetch <url> <dest-file> — up to 3 attempts (progress bar when stderr is a terminal)
fetch() {
  local attempt=1
  while [ "$attempt" -le 3 ]; do
    if command -v curl >/dev/null 2>&1; then
      if curl -fSL --retry 3 --connect-timeout 15 -o "$2" "$1"; then
        return 0
      fi
    elif command -v wget >/dev/null 2>&1; then
      if wget -q --tries=3 --timeout=30 -O "$2" "$1"; then
        return 0
      fi
    else
      red "This installer needs curl or wget — install either one and retry."
      return 1
    fi
    if [ "$attempt" -lt 3 ]; then
      yellow "Download attempt $attempt/3 failed — retrying in 2s…"
      sleep 2
    fi
    attempt=$((attempt + 1))
  done
  red "Download failed after 3 attempts: $1"
  red "Check your connection, or download manually: $DESKTOP_REPO/releases"
  return 1
}

# fetch_txt <url> → stdout, up to 3 attempts
fetch_txt() {
  local attempt=1
  while [ "$attempt" -le 3 ]; do
    if command -v curl >/dev/null 2>&1; then
      if curl -fsSL --retry 3 --connect-timeout 15 "$1"; then
        return 0
      fi
    elif command -v wget >/dev/null 2>&1; then
      if wget -qO- --tries=3 --timeout=30 "$1"; then
        return 0
      fi
    else
      red "This installer needs curl or wget — install either one and retry."
      return 1
    fi
    if [ "$attempt" -lt 3 ]; then
      sleep 2
    fi
    attempt=$((attempt + 1))
  done
  return 1
}

SUDO=""
if [ "$(id -u)" != "0" ] && command -v sudo >/dev/null 2>&1; then
  SUDO="sudo"
fi

usage() {
  echo "Nokiatis MUC for Linux — official installer (v$INSTALLER_VERSION)"
  echo ""
  echo "Usage:"
  echo "  install.sh                    install (or upgrade) the latest stable release"
  echo "  install.sh --uninstall        remove Nokiatis MUC"
  echo "  install.sh --help             this help"
  echo "  install.sh --version          print the installer version and exit"
  echo "  install.sh --channel beta     install the latest beta release"
  echo "  install.sh --pin 3.2.1        install exactly version 3.2.1 (overrides --channel)"
  echo "  install.sh --dry-run          show what would be installed, without changing anything"
  echo ""
  echo "One-liner:"
  echo "  curl -fsSL $SCRIPT_URL | bash"
  echo ""
  echo "Environment overrides:"
  echo "  NOKIATIS_PKG=deb|rpm|appimage   force a package flavour"
  echo "  NOKIATIS_VERSION=3.2.1          pin to a version (same as --pin)"
  echo "  NOKIATIS_CHANNEL=stable|beta    default channel (same as --channel)"
  echo "  NOKIATIS_TEST_OS_RELEASE=<file> pretend /etc/os-release is <file> (tests)"
  echo ""
  echo "macOS / Windows: this script is Linux-only — see $DESKTOP_REPO/releases"
  exit 0
}

# ─── argument parsing ───────────────────────────────────────────────────────
CHANNEL="${NOKIATIS_CHANNEL:-stable}"
PIN="${NOKIATIS_VERSION:-}"
DRY_RUN=0
UNINSTALL=0

while [ $# -gt 0 ]; do
  case "$1" in
    --help|-h)
      usage ;;
    --version)
      echo "nokiatis-muc install.sh $INSTALLER_VERSION"
      exit 0 ;;
    --uninstall)
      UNINSTALL=1 ;;
    --dry-run)
      DRY_RUN=1 ;;
    --channel)
      if [ $# -lt 2 ]; then red "--channel needs a value: stable or beta."; exit 1; fi
      CHANNEL="$2"; shift ;;
    --channel=*)
      CHANNEL="${1#--channel=}" ;;
    --pin)
      if [ $# -lt 2 ]; then red "--pin needs a version, e.g. --pin 3.2.1."; exit 1; fi
      PIN="$2"; shift ;;
    --pin=*)
      PIN="${1#--pin=}" ;;
    *)
      red "Unknown option: $1"
      red "Run with --help to see the supported options."
      exit 1 ;;
  esac
  shift
done

case "$CHANNEL" in
  stable|beta) ;;
  *)
    red "Invalid channel: $CHANNEL (must be stable or beta)."
    exit 1 ;;
esac

# Normalise a pinned version: accept "3.2.1" or "v3.2.1".
if [ -n "$PIN" ]; then
  PIN="${PIN#v}"
  if [ -z "$PIN" ]; then
    red "Invalid pinned version (empty after stripping 'v')."
    exit 1
  fi
fi

[ "$(uname -s)" = "Linux" ] || { red "This installer is for Linux only."; red "macOS / Windows builds: $DESKTOP_REPO/releases"; exit 1; }

# ─── CPU architecture ───────────────────────────────────────────────────────
ARCH="$(uname -m)"
DEB_ARCH=""
case "$ARCH" in
  x86_64|amd64) ARCH="x86_64"; DEB_ARCH="amd64" ;;
  aarch64|arm64) ARCH="aarch64"; DEB_ARCH="arm64" ;;
  *)
    red "Unsupported CPU architecture: $ARCH."
    red "Pick a package manually: $DESKTOP_REPO/releases"
    exit 1
    ;;
esac

# ─── uninstall mode ─────────────────────────────────────────────────────────
if [ "$UNINSTALL" -eq 1 ]; then
  if command -v dpkg >/dev/null 2>&1 && dpkg -s nokiatis >/dev/null 2>&1; then
    if [ -n "$SUDO" ] || [ "$(id -u)" = "0" ]; then
      green "Removing the nokiatis package (apt)…"
      $SUDO apt-get remove -y nokiatis || yellow "apt could not remove it"
    else
      red "Removing the .deb needs sudo — re-run with sudo."
    fi
  elif command -v rpm >/dev/null 2>&1 && rpm -q nokiatis >/dev/null 2>&1; then
    if [ -n "$SUDO" ] || [ "$(id -u)" = "0" ]; then
      green "Removing the nokiatis package (rpm)…"
      if command -v dnf >/dev/null 2>&1; then
        $SUDO dnf remove -y nokiatis || yellow "dnf could not remove it"
      else
        $SUDO zypper --non-interactive remove nokiatis || yellow "zypper could not remove it"
      fi
    else
      red "Removing the .rpm needs sudo — re-run with sudo."
    fi
  else
    yellow "No system package found — removing the AppImage files only."
  fi
  rm -f "$HOME/.local/bin/Nokiatis-MUC.AppImage" \
        "$HOME/.local/share/applications/$APP_ID.desktop" \
        "$HOME/.local/share/icons/nokiatis.png" 2>/dev/null || true
  rm -rf "$HOME/.local/share/nokiatis-muc" 2>/dev/null || true
  green "Done — Nokiatis MUC removed. (Thanks for trying it.)"
  exit 0
fi

# ─── distro detection (os-release first, package managers as fallback) ──────
DISTRO_ID=""; DISTRO_NAME="Linux"; DISTRO_LIKE=""
OS_RELEASE_FILE="${NOKIATIS_TEST_OS_RELEASE:-/etc/os-release}"
if [ -r "$OS_RELEASE_FILE" ]; then
  # os-release is plain shell assignments (ID, NAME, ID_LIKE, …)
  # shellcheck disable=SC1090
  . "$OS_RELEASE_FILE"
  DISTRO_ID="${ID:-unknown}"
  DISTRO_NAME="${NAME:-Linux}"
  DISTRO_LIKE="${ID_LIKE:-}"
fi

FAMILY="unknown"
case " $DISTRO_ID $DISTRO_LIKE " in
  *"arch"*|*"cachyos"*|*"manjaro"*|*"endeavouros"*|*"garuda"*|*"artix"*|*"steamos"*)
    FAMILY="arch" ;;
  *"debian"*|*"ubuntu"*|*"mint"*|*"pop"*|*"zorin"*|*"elementary"*|*"neon"*)
    FAMILY="debian" ;;
  *"fedora"*|*"rhel"*|*"rocky"*|*"almalinux"*|*"centos"*|*"nobara"*)
    FAMILY="fedora" ;;
  *"suse"*|*"sles"*)
    FAMILY="suse" ;;
esac
if [ "$FAMILY" = "unknown" ]; then # e.g. minimal containers without os-release
  if command -v apt-get >/dev/null 2>&1; then FAMILY="debian"
  elif command -v dnf >/dev/null 2>&1; then FAMILY="fedora"
  elif command -v zypper >/dev/null 2>&1; then FAMILY="suse"
  elif command -v pacman >/dev/null 2>&1; then FAMILY="arch"
  fi
fi

# ─── choose the package flavour ─────────────────────────────────────────────
PKG=""
case "$FAMILY" in
  arch)   PKG="appimage" ;;
  debian) PKG="deb" ;;
  fedora) PKG="rpm" ;;
  suse)   PKG="rpm" ;;
  *)      PKG="appimage" ;;
esac
case "${NOKIATIS_PKG:-}" in
  deb|rpm|appimage) PKG="$NOKIATIS_PKG" ;;
  "") ;;
  *) red "NOKIATIS_PKG must be deb, rpm or appimage."; exit 1 ;;
esac

# A system package needs root; without sudo fall back to the AppImage
# (x64), which installs entirely under $HOME.
if [ "$PKG" != "appimage" ] && [ -z "$SUDO" ]; then
  if [ "$ARCH" = "x86_64" ]; then
    yellow "No sudo available — using the AppImage instead (installs under \$HOME)."
    PKG="appimage"
  else
    red "Installing .deb/.rpm packages needs root (sudo)."
    red "Grab a package manually: $DESKTOP_REPO/releases"
    exit 1
  fi
fi
if [ "$PKG" = "appimage" ] && [ "$ARCH" != "x86_64" ]; then
  red "The AppImage is x64-only. ARM (aarch64) systems should use the .deb"
  red "(Ubuntu/Debian) or .rpm (Fedora) package: $DESKTOP_REPO/releases"
  exit 1
fi

case "$PKG" in
  deb)      ASSET="nokiatis_${DEB_ARCH}.deb" ;;
  rpm)      ASSET="nokiatis_${ARCH}.rpm" ;;
  appimage) ASSET="nokiatis_x86_64.AppImage" ;;
esac

BINDIR="$HOME/.local/bin"
DEST="$BINDIR/Nokiatis-MUC.AppImage"
STAMP_DIR="$HOME/.local/share/nokiatis-muc"

# ─── resolve the release (version + SHA-256 straight from GitHub) ───────────
# Manifest source:
#   --pin <v>        → releases/download/v<v>/latest.txt (fallback: /<v>/latest.txt)
#   --channel beta   → releases/latest/download/beta.txt (a distinct beta manifest;
#                       if it is missing the installer aborts — it never
#                       silently installs stable as "beta")
#   default (stable) → releases/latest/download/latest.txt
echo ""
green "Nokiatis MUC for Linux — official installer"
echo "    by itzraynx & the Nokiatis team · $REPO_URL"
case "$DISTRO_ID" in
  cachyos) echo "    CachyOS detected — this is a first-class supported distro." ;;
esac
echo ""

green "Resolving the release (channel: $CHANNEL${PIN:+, pinned to $PIN})…"
MANIFEST=""
MANIFEST_URL=""
if [ -n "$PIN" ]; then
  PIN_TAG="v$PIN"
  if MANIFEST="$(fetch_txt "https://github.com/$REPO/releases/download/$PIN_TAG/latest.txt")"; then
    MANIFEST_URL="https://github.com/$REPO/releases/download/$PIN_TAG/latest.txt"
  elif MANIFEST="$(fetch_txt "https://github.com/$REPO/releases/download/$PIN/latest.txt")"; then
    MANIFEST_URL="https://github.com/$REPO/releases/download/$PIN/latest.txt"
  else
    red "Could not find release $PIN (tried tags v$PIN and $PIN)."
    red "Check the available releases: $DESKTOP_REPO/releases"
    exit 1
  fi
  DL_BASE="https://github.com/$REPO/releases/download/$PIN_TAG"
  # If the v-prefixed tag had no manifest, the bare tag is the download base.
  if [ "$MANIFEST_URL" = "https://github.com/$REPO/releases/download/$PIN/latest.txt" ]; then
    DL_BASE="https://github.com/$REPO/releases/download/$PIN"
  fi
elif [ "$CHANNEL" = "beta" ]; then
  MANIFEST_URL="$DL_BASE/beta.txt"
  MANIFEST="$(fetch_txt "$MANIFEST_URL")" || {
    red "No beta release manifest found (beta.txt)."
    red "The beta channel currently has no distinct beta build — nothing was installed."
    red "Install stable instead: curl -fsSL $SCRIPT_URL | bash"
    exit 1
  }
else
  MANIFEST_URL="$DL_BASE/latest.txt"
  MANIFEST="$(fetch_txt "$MANIFEST_URL")" || {
    red "Could not reach GitHub (releases of $REPO)."
    red "Check your connection, or download manually: $DESKTOP_REPO/releases"
    exit 1
  }
fi

VERSION="$(printf '%s\n' "$MANIFEST" | sed -n 1p)"
SHA256="$(printf '%s\n' "$MANIFEST" | awk -v a="$ASSET" '$2==a {print $1; exit}')"
if [ -z "$VERSION" ] || [ -z "$SHA256" ] || [ "${#SHA256}" != 64 ]; then
  red "Unexpected release manifest ($MANIFEST_URL) — aborting (nothing was installed)."
  exit 1
fi
# A pinned install must actually resolve to the pinned version.
if [ -n "$PIN" ]; then
  MANIFEST_VERSION="${VERSION#v}"
  if [ "$MANIFEST_VERSION" != "$PIN" ]; then
    red "Pinned version mismatch: asked for $PIN but the manifest says $VERSION."
    red "Aborting (nothing was installed)."
    exit 1
  fi
fi

case "$FAMILY $PKG" in
  "arch appimage")   green "$DISTRO_NAME ($ARCH) — AppImage install, no root needed." ;;
  "debian deb")      green "$DISTRO_NAME ($ARCH) — .deb package via apt." ;;
  "fedora rpm")      green "$DISTRO_NAME ($ARCH) — .rpm package via dnf." ;;
  "suse rpm")        green "$DISTRO_NAME ($ARCH) — .rpm package via zypper." ;;
  *)                 green "$DISTRO_NAME ($ARCH) — $PKG install." ;;
esac
green "Release: $VERSION ($ASSET, channel: $CHANNEL${PIN:+, pinned})"
green "Manifest: $MANIFEST_URL"

# Already newest? (AppImage keeps a small version stamp)
if [ "$PKG" = "appimage" ] && [ -x "$DEST" ] \
   && [ "$(cat "$STAMP_DIR/version" 2>/dev/null || true)" = "$VERSION" ]; then
  green "Already the newest version ($VERSION) — nothing to do."
  echo "    Reinstall from scratch any time: add --uninstall first."
  exit 0
fi

# ─── dry run: report the plan, change nothing ───────────────────────────────
if [ "$DRY_RUN" -eq 1 ]; then
  echo ""
  green "Dry run — nothing will be downloaded or installed."
  echo "  Version:   $VERSION"
  echo "  Channel:   $CHANNEL"
  echo "  Distro:    $DISTRO_NAME ($FAMILY, $ARCH)"
  echo "  Package:   $PKG ($ASSET)"
  echo "  SHA-256:   $SHA256"
  echo "  Download:  $DL_BASE/$ASSET"
  if [ "$PKG" = "appimage" ]; then
    echo "  Install:   $DEST (atomic rename, no root needed)"
  elif [ "$PKG" = "deb" ]; then
    echo "  Install:   apt install $ASSET (needs sudo)"
  else
    echo "  Install:   dnf/zypper install $ASSET (needs sudo)"
  fi
  exit 0
fi

# ─── download + verify ──────────────────────────────────────────────────────
# Fail-open: everything below happens in a temp dir. The existing install
# is never touched until the download's SHA-256 has been verified, and the
# AppImage swap is a single atomic rename — a failure at any point leaves
# the previous version intact.
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

green "Downloading…"
fetch "$DL_BASE/$ASSET" "$TMP/$ASSET" || {
  red "Download failed — aborting (nothing was installed, existing install untouched)."
  exit 1
}

green "Verifying SHA-256…"
printf '%s  %s\n' "$SHA256" "$ASSET" | (cd "$TMP" && sha256sum -c -) || {
  red "Checksum mismatch — the download was corrupted or tampered with."
  red "Aborted: nothing was installed and your existing install was left untouched."
  red "Retry the command; if it keeps failing, report it: $REPO_URL/issues"
  exit 1
}

# ─── install ────────────────────────────────────────────────────────────────
have_libfuse2() {
  ldconfig -p 2>/dev/null | grep -q 'libfuse\.so\.2' && return 0
  local d
  for d in /usr/lib /usr/lib64 /usr/lib/x86_64-linux-gnu /usr/lib/aarch64-linux-gnu /usr/local/lib; do
    [ -e "$d/libfuse.so.2" ] && return 0
  done
  return 1
}

# AppImages mount through libfuse2 when present; otherwise each launch
# self-extracts (works everywhere, just a slower start). On Arch-family
# (CachyOS, Arch, Manjaro…) we can install fuse2 via pacman for the fast path.
ensure_fuse2() {
  have_libfuse2 && return 0
  if command -v pacman >/dev/null 2>&1; then
    if [ -n "$SUDO" ] || [ "$(id -u)" = "0" ]; then
      green "Installing fuse2 via pacman (lets the AppImage start instantly —"
      green "your password may be asked)…"
      if $SUDO pacman -S --needed --noconfirm fuse2; then
        have_libfuse2 && return 0
      fi
      yellow "fuse2 could not be installed — the app will self-extract on launch instead."
      return 1
    fi
    yellow "No sudo — the app will self-extract on each launch (first start is slower)."
    return 1
  fi
  yellow "libfuse2 not found — the app will self-extract on each launch (first start is slower)."
  return 1
}

install_deb() {
  green "Installing with apt (your password may be asked)…"
  if ! $SUDO apt-get install -y "$TMP/$ASSET"; then
    yellow "The package lists look stale — refreshing and retrying…"
    $SUDO apt-get update -qq
    $SUDO apt-get install -y "$TMP/$ASSET"
  fi
}

install_rpm() {
  if command -v dnf >/dev/null 2>&1; then
    green "Installing with dnf (your password may be asked)…"
    $SUDO dnf install -y "$TMP/$ASSET"
  else
    green "Installing with zypper (your password may be asked)…"
    $SUDO zypper --non-interactive install --allow-unsigned-rpm "$TMP/$ASSET"
  fi
}

install_appimage() {
  green "Installing the AppImage to ~/.local/bin (no root needed)…"
  mkdir -p "$BINDIR"
  # Atomic swap: stage beside the destination, then rename. If anything
  # fails before the rename, the previous AppImage is still in place.
  cp "$TMP/$ASSET" "$DEST.tmp"
  chmod 0755 "$DEST.tmp"
  mv -f "$DEST.tmp" "$DEST"

  # Menu icon: pull the icon out of the AppImage itself. The bundled
  # .DirIcon and root nokiatis.png are symlinks into usr/share/icons —
  # extract the whole chain, then pick the first source that resolves.
  ICON="$HOME/.local/share/icons/nokiatis.png"
  mkdir -p "$HOME/.local/share/icons"
  if [ ! -f "$ICON" ]; then
    for pat in 'usr/share/icons/hicolor/512x512/apps/nokiatis.png' \
               'usr/share/icons' '.DirIcon' 'nokiatis.png'; do
      ( cd "$TMP" && "$DEST" --appimage-extract "$pat" >/dev/null 2>&1 ) || true
    done
    ICON_SRC=""
    if [ -f "$TMP/squashfs-root/usr/share/icons/hicolor/512x512/apps/nokiatis.png" ]; then
      ICON_SRC="$TMP/squashfs-root/usr/share/icons/hicolor/512x512/apps/nokiatis.png"
    elif [ -e "$TMP/squashfs-root/.DirIcon" ]; then
      ICON_SRC="$TMP/squashfs-root/.DirIcon"   # cp -L follows the chain
    elif [ -e "$TMP/squashfs-root/nokiatis.png" ]; then
      ICON_SRC="$TMP/squashfs-root/nokiatis.png"
    fi
    if [ -n "$ICON_SRC" ]; then
      cp -L "$ICON_SRC" "$ICON" 2>/dev/null || rm -f "$ICON"
    fi
  fi
  ICON_LINE="Icon=nokiatis"
  [ -f "$ICON" ] && ICON_LINE="Icon=$ICON"

  EXEC_LINE="Exec=$DEST %u"
  ensure_fuse2 || EXEC_LINE="Exec=env APPIMAGE_EXTRACT_AND_RUN=1 $DEST %u"

  mkdir -p "$HOME/.local/share/applications"
  cat > "$HOME/.local/share/applications/$APP_ID.desktop.tmp" <<DESKTOP_ENTRY
[Desktop Entry]
Name=Nokiatis MUC
Comment=Desktop music player — YouTube Music, lossless audio, offline downloads
$EXEC_LINE
$ICON_LINE
Terminal=false
Type=Application
Categories=Audio;Music;AudioVideo;
MimeType=x-scheme-handler/nokiatis;
StartupWMClass=com.nokiatis.muc
X-Nokiatis-Version=$VERSION
DESKTOP_ENTRY
  mv -f "$HOME/.local/share/applications/$APP_ID.desktop.tmp" \
        "$HOME/.local/share/applications/$APP_ID.desktop"

  command -v update-desktop-database >/dev/null 2>&1 \
    && update-desktop-database "$HOME/.local/share/applications" >/dev/null 2>&1 || true

  mkdir -p "$STAMP_DIR"
  printf '%s\n' "$VERSION" > "$STAMP_DIR/version"

  case ":$PATH:" in
    *":$BINDIR:"*) ;;
    *) yellow "Tip: add $BINDIR to your PATH to launch it from a terminal." ;;
  esac
}

case "$PKG" in
  deb)      install_deb ;;
  rpm)      install_rpm ;;
  appimage) install_appimage ;;
esac

# ─── done + credits ─────────────────────────────────────────────────────────
echo ""
green "Done — Nokiatis MUC $VERSION installed."
if [ "$PKG" = "appimage" ]; then
  echo "  • Find “Nokiatis MUC” in your app menu, or run:  ~/.local/bin/Nokiatis-MUC.AppImage"
else
  echo "  • Find “Nokiatis MUC” in your app menu, or run:  nokiatis"
fi
echo "  • Sign in with your Nokiatis account — library, playlists and the"
echo "    phone ↔ PC ecosystem (two live players, resume at the exact second)"
echo "    sync instantly with the Android app."
echo "  • Upgrade any time: re-run this same command."
echo "  • Uninstall:  curl -fsSL $SCRIPT_URL | bash -s -- --uninstall"
echo ""
echo "  About"
echo "  ─────"
echo "  Nokiatis MUC — built by itzraynx & the Nokiatis team (closed source)."
echo "    Android app:   github.com/itzraynx/nokiatis-muc"
echo "    This channel:  $REPO_URL"
echo "  Made possible by open-source projects:"
echo "    media_kit (libmpv audio engine) · LRCLIB (synced lyrics)"
echo "    NewPipe (extraction logic) · Limusic (InnerTube fast path)"
echo "    fluent_ui (WinUI design system)"
echo "  Community: Discord discord.gg/eaEnPfGA9e"
