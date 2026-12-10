<div align="center">

<img src="nokiatis-logo.png" width="120" alt="Nokiatis MUC" />

# Nokiatis MUC — PC Update Channel

**The official download & auto-update repository for the Nokiatis MUC desktop app.**

Windows · Linux (x64 & arm64) · macOS (Apple Silicon)

</div>

---

## Why this repository exists

Nokiatis MUC for PC is a **closed-source** application — its development
repository is private. A private repo's GitHub API answers `404` to the
public, which would silently break every in-app update check, and the app
must never ship its source to install it.

This repository is the public **update channel**: it carries the release
binaries, their SHA-256 checksums and the Linux one-line installer — nothing
else. The app polls `releases/latest` here on every launch and installs
updates from these assets.

## Install (Linux, one line)

```bash
curl -fsSL https://raw.githubusercontent.com/itzraynx/nokiatis-pc-updates/main/install.sh | bash
```

The installer detects your distro and CPU (CachyOS / Arch / Manjaro /
Ubuntu / Debian / Mint / Pop!_OS / Fedora / Nobara / RHEL / Rocky /
openSUSE · x64 & arm64), downloads the matching package from the newest
release here, **verifies its SHA-256**, and installs it
(AppImage → `~/.local/bin`, `.deb` via apt, `.rpm` via dnf/zypper).

Re-run the same command any time to upgrade to the newest release.
Uninstall:

```bash
curl -fsSL https://raw.githubusercontent.com/itzraynx/nokiatis-pc-updates/main/install.sh | bash -s -- --uninstall
```

Manual downloads: [latest release](https://github.com/itzraynx/nokiatis-pc-updates/releases/latest)
(`nokiatis_x86_64.AppImage`, `nokiatis_amd64.deb`, `nokiatis_arm64.deb`,
`nokiatis_x86_64.rpm`, `nokiatis_aarch64.rpm`, Windows
`setup.exe` / portable `.zip`, macOS `.zip`).

## In-app updates are mandatory

From v3.2.0 the updater **enforces** updates:

- a check runs automatically a few seconds after every launch, and on
  demand in **Settings → About → Check for updates**;
- every release is **required** by default — the update dialog cannot be
  dismissed, there is no "remind me later" and no "don't show again";
- downloads resume after interruptions and are verified against the
  release's `SHA256SUMS` before anything is launched;
- AppImage builds update **in place** (your launcher path and menu entry
  stay the same) and restart automatically; `.deb`/`.rpm` updates open in
  your system installer;
- a release is skippable only when its notes carry the `[optional]`
  marker — a deliberate choice by the maintainers, not the default.

## Verifying a download yourself

Each release attaches `latest.txt` (line 1 = version, then one
`<sha256>  <file>` per package) and `SHA256SUMS`:

```bash
curl -fsSL -o nokiatis_amd64.deb \
  https://github.com/itzraynx/nokiatis-pc-updates/releases/latest/download/nokiatis_amd64.deb
curl -fsSL https://github.com/itzraynx/nokiatis-pc-updates/releases/latest/download/SHA256SUMS
sha256sum -c --ignore-missing SHA256SUMS
```

## For maintainers

Publishing a release (after the desktop CI has built its `v<version>`
release in the private repo):

```bash
GH_TOKEN=<token> ./publish.sh 3.2.0
```

`publish.sh` downloads the official packages, renames them to the stable
asset names above, publishes the release **here** (the feed every 3.2.0+
build polls), mirrors it to the legacy `nokiatis-linux` feed (which
builds up to 3.1.x still poll), and attaches `latest.txt` + `SHA256SUMS`.
Releases are mandatory unless published with `NOKIATIS_OPTIONAL=1`.

Verification evidence (protocol-level test results for the shipped
Discord IPC engine and the update-feed decision logic) lives in the
private desktop repository under `verify/` — it exercises app code, so it
is not published here.

## Community

- Discord: <https://discord.gg/eaEnPfGA9e>
- Android app: [nokiatis-muc](https://github.com/itzraynx/nokiatis-muc)
- Bug reports: [issues](https://github.com/itzraynx/nokiatis-pc-updates/issues)

---

Nokiatis MUC is a closed-source app by itzraynx & the Nokiatis team.
Made possible by open-source projects: media_kit (libmpv) · LRCLIB ·
NewPipe · Limusic · fluent_ui.
