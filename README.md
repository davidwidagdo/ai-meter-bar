<h1 align="center">AI Meter Bar</h1>

<p align="center">AI quota, Claude profiles, VPN, network meters and Wi-Fi portal sign-in, in the macOS menu bar.</p>

<p align="center">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white">
  <img alt="macOS" src="https://img.shields.io/badge/macOS-26%2B-000000?logo=apple&logoColor=white">
  <img alt="AppKit" src="https://img.shields.io/badge/AppKit-menu_bar-147EFB?logo=apple&logoColor=white">
</p>

<p align="center">
  <img alt="The panel with sample data: Wi-Fi status, two VPN rows with connect buttons, four Claude profiles with quota bars, other tools, CPU and RAM" src="docs/screenshot.jpg" width="380">
</p>

## Menus

**Menu bar**
- **Menu bar icon** - the gauge opens the panel; it shows your chosen quotas, and a small shield when a VPN is up.

**Panel** (opens from the icon)
- **Header** - Wi-Fi status, live speed, a sign-in alert when the network needs one, today's usage (opens Usage History), **Refresh** and **Settings**.
- **Claude Profiles** - quota bars per profile, one-click open, and **New profile**.
- **Other Tools** - Claude Code, Codex and Antigravity quota; OpenCode, GitHub Copilot and Cursor show when they were last used.
- **VPN** - one row per VPN with connect and disconnect.
- **Recent Sessions** - the latest local AI sessions, collapsible.
- **CPU, RAM and Pressure** - with a button that opens Activity Monitor.

**Settings window**
- **Claude** - which profiles appear, their names, colors and launchers, and live quota from Claude Code.
- **Display** - menu bar content, quota as left or used, units, which tools and VPNs appear.
- **Portal** - auto-login, sign-in details, check interval, **Detect** and **Diagnose**.
- **General** - update interval, Wi-Fi interface, start at login, notifications, usage history, log, Quit.

## Features

- **AI quota.** Live Claude quota per account from Claude Code (5-hour, weekly and per-model windows, with reset times), plus live Codex and Antigravity quota, each with its age.
- **Claude profiles.** Open a profile in one click, create one with its own launcher, or move one to the Trash.
- **VPN.** Connect or disconnect each VPN with one click, without opening the VPN app.
- **Portal sign-in.** Signs in to a Wi-Fi login page by itself after a network change or wake; **Detect** finds a new portal's address.
- **Notifications (optional).** A failed sign-in, a VPN that dropped, or a quota at 10% or less, once per reset.
- **Meters.** Speed, today's usage, 30-day history, CPU, RAM and memory pressure.
- **Light.** Each tool is asked for a moment and ended again, about once a minute while the menu bar shows AI quota. No helper stays running, and live reads pause in Low Power Mode.

## How it works

```mermaid
flowchart TD
  A[Claude Code and Claude usage files] --> P[Panel and menu bar]
  B[Codex and Antigravity] --> P
  V[VPNs in macOS] --> P
  N[Wi-Fi and system] --> P
  P -->|Connect or Disconnect| M[macOS starts or stops the VPN]
```

Portal sign-in sends the password only after every check passes:

```mermaid
flowchart TD
  T[Network change, wake or poll] --> P{Internet works?}
  P -->|yes| C[Connected]
  P -->|no| G{Your portal's page?}
  G -->|no| I[Nothing sent]
  G -->|yes| H{Form posts to your<br/>portal or gateway?}
  H -->|no| I
  H -->|yes| L[Send username and<br/>Keychain password]
  L --> R{Session live?}
  R -->|yes| C
  R -->|portal still asks| W[Wait 1, 5, then 15 minutes]
```

## Getting started

Requires macOS 26 or later on Apple Silicon and the Xcode Command Line Tools. There are no third-party dependencies.

```sh
cd macos-app
./build.sh --install
open "/Applications/AI Meter Bar.app"
```

1. Click the gauge in the menu bar to open the panel.
2. **Portal sign-in:** join the Wi-Fi while signed out. The panel says "This Wi-Fi has a login page"; click **Set up**, check the address **Detect** filled in, type the username and password, then **Save**.
3. **VPN:** a VPN shows up once it is listed in System Settings, VPN. For OpenVPN Connect this needs version 3.9 or later. Hide any VPN in **Settings**, **Display**.

## Scripts

| Command | What it does |
| --- | --- |
| `macos-app/build.sh` | Builds the app and a `.dmg`; `--no-dmg` skips the image, `--install` copies the app to `/Applications` |
| `macos-app/Tests/run.sh` | Unit tests |
| `macos-app/make-appicon.swift` | Regenerates the app icon |
| `macos-app/make-signing-identity.sh` | Run once: a local signing identity, so rebuilds stop asking for Keychain access; asks for your password |
| `discover-portal.sh` | Shows a portal's login form when **Detect** cannot read it; copy `config.example` to `config` first |

## Releases

Versions follow [Semantic Versioning](https://semver.org) as `vMAJOR.MINOR.PATCH`: one git tag and one GitHub Release
per version, cut from `main`. The version lives in `macos-app/Info.plist`, and the release PR bumps it as its last
commit.

- **PATCH**: bug fixes, performance, text or style polish.
- **MINOR**: a new tool row, panel card, setting or integration; existing settings keep working.
- **MAJOR**: you must act to upgrade, such as a removed feature, a sign-in or setting to enter again, or a new system permission.
- Docs and test-only changes ship with the next release. Build and install from the tagged commit, so the app's version matches the release.

## Security and privacy

- The portal password lives only in the Keychain, and goes only to the Login URL's address, or to the Wi-Fi gateway once your portal marker matches.
- It is saved with the Login URL and marker. If either is changed outside Settings, sign-in is refused until you save again.
- Logs never contain a password, portal address, IP or VPN name.
- The bar holds no AI login and reads none. Claude Code and Codex are asked through their own commands, which sign themselves in; Antigravity is asked only on this Mac's loopback address.
- Claude Code starts in safe mode for each read, so your hooks, plugins and MCP servers do not run.
- The VPN app keeps its profiles and passwords. The bar stores only the IDs of VPNs you hide.
- Portals use plain HTTP, so sign in only on networks you trust.

## Limits

- Live Claude quota needs Claude Code, signed in to the same account as the profile. It is found in `~/.local/bin`, Homebrew's folders or `~/.claude/local`; other accounts are found as hidden folders in your home folder that Claude Code has set up.
- Without Claude Code, Claude's usage is only as fresh as Claude's last save. When Claude pauses its own check, use **Refresh** in Claude's menu bar menu.
- Claude Code's usage request is not a public interface either, so an update could change it; the bar then falls back to Claude's usage file.
- Antigravity's quota needs Antigravity to be open. Its local server and Claude's `--user-data-dir` option are not public interfaces, so an update could change them.
- One VPN app runs one tunnel at a time, so connecting a second profile of the same app ends the first.
- MikroTik CHAP portals are not supported. **Diagnose** tells you if a page looks like one.
- Builds are ad-hoc signed until you run `make-signing-identity.sh` or set `CODESIGN_IDENTITY`, so each rebuild asks once for Keychain access.

Developer notes: [macos-app/README.md](macos-app/README.md).

## Credits

Tool marks come from [Lobe Icons](https://github.com/lobehub/lobe-icons) 1.98.0 (MIT). The trademarks belong to their owners, and the marks only identify each tool.

Built by [David Immanuel Widagdo](https://github.com/davidwidagdo). Licensed under [MIT](LICENSE).
