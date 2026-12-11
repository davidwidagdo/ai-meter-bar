# AI Meter Bar app

Developer notes. See the [main README](../README.md) for what the app does.

## Run modes

| Argument | What it does |
| --- | --- |
| `--dump-status` | Prints local AI readings as JSON with profile names masked, then exits. Touches neither the Keychain nor the portal |
| `--demo-data` | Runs with invented data and its own preferences. Writes nothing to real settings, profiles or the Keychain |

## Source map

| Area | Files |
| --- | --- |
| Portal sign-in | `SignInCycle`, `PortalClient`, `CappedFetch`, `LoginForm`, `LoginOutcome`, `LoginThrottle`, `PortalDiagnostics`, `Keychain`, `PortalSecret` |
| VPN | `VPN` (list parser and row model), `VPNController` |
| Meters | `MeterClock`, `SpeedMonitor`, `SystemMonitor`, `UsageStore`, `UsageHistoryWindowController` |
| AI usage | `LocalUsageReaders`, `LiveUsage`, `UsageModels`, `AIUsageCoordinator` |
| Claude profiles | `ClaudeProfiles`, `ClaudeInstances`, `ClaudeLauncher`, `Monogram`, `NewProfileWindowController` |
| Interface | `StatusPopoverController`, `PopoverContentView`, `PopoverKit`, `ProviderMark`, `MenuBarRenderer`, `Notifier` |
| Settings | `SettingsWindowController`, `SettingsKit`, one file per tab: `SettingsClaudeTab`, `SettingsDisplayTab`, `SettingsPortalTab`, `SettingsGeneralTab` |

## Build

`build.sh` uses system tools only, compiles every file in `Sources`, warns when uncommitted or untracked files are part of the build, and stamps the commit into `Info.plist` as `AIMeterBarCommit` (`-dirty` when it warned). It signs with `AI Meter Bar Local Signing` when `make-signing-identity.sh` made it, otherwise ad-hoc.

## Behavior worth knowing

**Portal**
- **Cycle.** `SignInCycle` owns the checks, the poll timer and the pause after a rejection; `AppDelegate` only forwards network, sleep and wake events. Tests drive it with a fake portal.
- **Pace.** Checks run at the chosen interval while signed out and every 30 s once connected (never faster than the setting). A network change or wake checks at once.
- **Setup.** With no username, or neither a Login URL nor a marker, a login page is offered for setup and no password is read or sent. **Detect** follows the probe to the page, fills the Login URL with where its form posts and, for a redirected name, the marker. It never reads the Keychain and saves nothing until **Save**.
- **Gates.** The page must hold a login form, or the Portal marker when one is set. A form must post to the Login URL's scheme, host and port, or upgrade it to https. Without a Login URL, it goes only to the Wi-Fi gateway after the marker matches.
- **Origin.** A page is judged by the addresses its connection used: one served by this Mac is ignored, and one that did not arrive over Wi-Fi (a VPN, another link) is not signed in to. A body stops at 1 MB while it downloads.
- **Marker.** Use text only your portal's page shows. A value found in the app's own addresses, such as the Apple probe URL or `<gateway>/login`, is ignored, and **Diagnose** says so.
- **VPN owns DNS.** With a marker and an http Login URL, the gateway's own `/login` page is tried first, then the portal's name, and the gateway again only if the name does not answer. An https Login URL always uses the portal's name, so TLS can check it.
- **Results.** A login fails only when the portal still asks for credentials. No evidence, or a sleep during the check, means check again.
- **After a rejection.** Automatic attempts wait 1, 5, then 15 minutes, per network. Sign in Now and saving Settings clear the wait.
- **Sleep.** Automatic checks stop while the Mac sleeps, including dark wakes.
- **Redirects.** Followed only over http and https, never to a loopback address.
- **Password.** Saving replaces the Keychain item, so it keeps this app's access list, and restores the old value if the save fails. The item also holds the Login URL and marker it was saved for (`PortalSecret`); a sign-in with other values is refused. An item from before this still works until the next save on the Portal tab.
- **HTTP.** `NSAllowsArbitraryLoads` is on because portals and the connectivity probe use plain HTTP.

**AI usage**
- **Live numbers.** At launch, on panel open and every minute while the menu bar shows AI quota (not in Low Power Mode), at most every 30 seconds; Claude Code at most every 2 minutes. Claude Code: `claude --safe-mode --print` with stream-json input, one process per config folder, asked `get_usage`, then ended. Codex: `codex app-server` from a fixed path, asked for rate limits, then ended. Antigravity: its `language_server` on the loopback ports that process owns. Session values are never stored or logged.
- **Accounts.** Each Claude sample names its account; profiles on one account show its newest reading. A live reading under 15 minutes old wins over a file sample. A Claude Code account no profile uses gets its own row. The account ID is never shown or logged.
- **Vendor files.** Opened without following a link, then checked on the open file: regular, owned by this user, bounded.
- **Stale readings.** A tool that answers with no numbers, as after a sign-out, clears its last reading; no answer keeps it. Antigravity's reply counts only if the same server process is still running.

**VPN**
- **Listing.** `scutil --nc list` at launch, panel open, wake and Save. A failed listing keeps the last one. Status then comes from `SCNetworkConnection` events, with no polling.
- **Connect.** Lingers, so the VPN stays up when the bar quits. A connect waits 45 seconds; one that drops back shows as failed and offers the VPN's own app. Stop works while connecting.
- **Privacy.** No VPN profile, password, host or name is stored or logged. Only the IDs of hidden VPNs stay in the app's preferences.

**Interface**
- **Panel grid.** `UI` holds the tile, row and action sizes, so columns line up from the header to Recent Sessions.
- **Settings.** A compact 470 pt window with small controls and 30 pt rows (`SettingsUI`); it fits the shown tab's height.
- **Tool rows.** The action column opens the tool's app when it is installed, named after the app that opens (Copilot opens VS Code).
- **Notifications.** Off by default. Turning them on asks macOS once. Each kind alerts once: a sign-in that needs the settings, a VPN that went down without the panel's Stop, a shown quota at 10% or less until it resets.
- **Meters.** One update interval drives speed, CPU and RAM; in Low Power Mode it is 5 s. Redrawing the menu bar item is the app's main steady cost, so the interval is the lever.
- **Refresh.** Profile and VPN rows update in place, and tool rows are rebuilt only when their content changed; the refresh button is a spinner while a read runs. Settings and Usage History are released when closed.
- **Move to Trash.** Never Default or a running profile, and only a launcher this app built goes with it.
- **Launchers.** "Launcher ready" also counts a `Claude - <name>.app` made by hand in `~/Applications`, `/Applications` or the iCloud Automator folder.
