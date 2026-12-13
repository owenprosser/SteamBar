# SteamBar Agent (Windows)

Tray app for the gaming PC. It serves the PC's Steam games to the SteamBar menu bar app on the Mac, launches the game the Mac asks for, and hands the desk back to the Mac when that game exits: the monitor input via DDC/CI and the Logitech keyboard and mouse via HID++ Change Host.

## Install

Download `SteamBarAgentSetup-<version>.exe` from the repository's [Releases](https://github.com/owenprosser/SteamBar/releases) (tags `agent-v…`) and run it. It installs for your user only, into `%LOCALAPPDATA%\Programs\SteamBarAgent`, and adds:

- a Start menu entry (searchable as "SteamBar Agent") and an entry in Settings › Apps › Installed apps for uninstalling;
- optionally, start at sign-in (the same setting as the tray's Start at Login);
- optionally, a Windows Firewall rule letting the Mac connect on private networks. This is the only step that asks for administrator permission.

The installer isn't code-signed, so SmartScreen shows "Windows protected your PC" the first time: click More info › Run anyway. Updates installed from the tray menu don't show this.

Uninstalling removes the exe, the Start menu entry, the start-at-sign-in entry and the firewall rule, and asks whether to delete `%APPDATA%\SteamBarAgent` (config, token and log).

There's also `SteamBarAgent-<version>-portable.zip`, the bare exe, for running without installing.

## Updates

Ten minutes after it starts, then once a day, the agent asks GitHub for the newest `agent-v…` release. When there's a newer one, a balloon says so and the tray menu gains **Update to <version>** at the top; **Check for Updates** asks straight away. The tray menu also shows the running version.

Choosing Update downloads the installer, checks it against the release's `SHA256SUMS.txt`, runs it silently and quits; the installer replaces the exe and starts the new version (about 5 seconds without the agent). Nothing installs without that click. A portable copy (not in the installer's folder) opens the release page instead, and local builds (version 0.0.0) don't check automatically.

## Releasing

Push a tag `agent-v<major>.<minor>.<patch>`:

```sh
git tag agent-v1.0.0
git push origin agent-v1.0.0
```

`.github/workflows/agent-release.yml` runs the tests on a Windows runner, publishes the exe with that version, builds the installer with Inno Setup (`installer/SteamBarAgent.iss`), zips the portable exe, writes `SHA256SUMS.txt` and creates the GitHub release with all three. Running the workflow by hand (Actions › Agent release › Run workflow) builds a 0.0.0 installer as a downloadable artifact without making a release, for trying the installer out.

## Build

Requires the .NET 10 SDK. Builds on Windows or macOS (Windows targeting is enabled, so the Windows-only project compiles on a Mac).

```sh
cd windows
dotnet build SteamBarAgent.sln     # all projects, warnings are errors
dotnet test SteamBarAgent.sln      # Core unit tests (run anywhere)
```

Publish a single self-contained exe (no .NET runtime needed on the PC):

```sh
cd windows
dotnet publish SteamBarAgent/SteamBarAgent.csproj -c Release -r win-x64 --self-contained \
  -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true
```

The exe is `windows/SteamBarAgent/bin/Release/net10.0-windows/win-x64/publish/SteamBarAgent.exe`. Without the installer, copy it somewhere permanent on the PC, e.g. `%LOCALAPPDATA%\Programs\SteamBarAgent\`, **before the first run**: Windows Firewall rules are tied to the exe's path, so running it from Downloads and moving it later means a new prompt and a stale rule. Windows SmartScreen may block the unsigned exe the first time: click More info › Run anyway.

## First run

1. Run SteamBar Agent (from the installer's last page, the Start menu, or `SteamBarAgent.exe` in its permanent folder). A tray icon appears (on Windows 11 it may be under the ^ overflow arrow; drag it out to keep it visible) and it creates `%APPDATA%\SteamBarAgent\config.json` with defaults. Until a token is set every request gets 401, and a "no token" balloon and the tray tooltip ("SteamBar Agent (no token)") say so.
   Unless the installer added the firewall rule, Windows Defender Firewall then shows an "Allow access" prompt for `steambaragent.exe`: tick **Private networks**, click Allow, and approve the admin prompt.
2. On the Mac: SteamBar › Settings… › PC › Generate, then Copy.
3. Tray menu › Open Config, paste the token into `"token"`, save, then tray menu › Reload Config.
4. Firewall: the Allow access prompt in step 1 creates the rule. If you dismissed it, or the Mac's Connect times out, see Troubleshooting below. Your home network must be marked Private (Settings › Network & internet).
5. Tray menu › Start at Login, if you didn't choose it in the installer (adds an `HKCU\…\CurrentVersion\Run` entry).
6. On the Mac: Settings › PC, enter the PC's IP address or name, then Connect. It shows the PC's name and stores its MAC address for Wake-on-LAN.

Logs: `%APPDATA%\SteamBarAgent\agent.log` (rotates to `agent.log.1` at about 1 MB).

## Troubleshooting

- The Mac's Connect times out: Windows Firewall is the usual cause. Open `wf.msc` › Inbound Rules, delete any Block rules for `steambaragent.exe` (clicking Cancel on the Allow access prompt creates them), and make sure the network is Private. Then restart the agent to get the prompt again and Allow it, or add a rule by hand in an elevated Command Prompt:

  ```bat
  netsh advfirewall firewall add rule name="SteamBar Agent" dir=in action=allow protocol=TCP localport=47830 profile=private
  ```

  Use your `port` if you changed it.
- A game doesn't start: Steam UI prompts on the PC (launch-options picker, login, update, "game is updating") are invisible from the Mac. They show up as a 60 s "game didn't start" timeout. Check the PC screen.

## Config (`%APPDATA%\SteamBarAgent\config.json`)

```json
{
  "token": "",
  "port": 47830,
  "macInput": "0x0F",
  "pcInput": "0x11",
  "devices": [
    { "name": "MX Keys", "productId": "0xB35B", "macChannel": 1, "pcChannel": 2, "enabled": true },
    { "name": "MX Master 3S", "productId": "0xB034", "macChannel": 1, "pcChannel": 2, "enabled": false }
  ]
}
```

| Field | Meaning |
|---|---|
| `token` | Shared secret from the Mac's Settings › PC. Empty = all requests rejected. Changes apply on Reload Config. |
| `port` | HTTP port, listening on all IPv4 addresses (`0.0.0.0`). Changing it restarts the server on Reload Config. |
| `macInput`, `pcInput` | Monitor input codes (DDC VCP 0x60 values). Common: DisplayPort 1 `0x0F`, DisplayPort 2 `0x10`, HDMI 1 `0x11`, HDMI 2 `0x12`, USB-C `0x1B`. Use the same values as the Mac's Settings › Display. |
| `devices[].productId` | Logitech Bluetooth product ID (same as the Mac's Settings › Devices). |
| `devices[].macChannel`, `pcChannel` | Easy-Switch channel (1–3) the device uses for each machine. |
| `devices[].enabled` | Whether the device follows the desk. |

Numbers may be written as hex strings (`"0x0F"`) or plain decimals (`15`). Comments and trailing commas are allowed.

## Wake-on-LAN

The Mac wakes the PC with a magic packet to the MAC address it learned on Connect.

- BIOS/UEFI: enable "Wake on LAN" / "Power On By PCI-E" and disable "ErP Ready" / deep sleep (names vary by board).
- Device Manager › your Ethernet adapter › Properties:
  - Power Management: tick "Allow this device to wake the computer" and "Only allow a magic packet to wake the computer".
  - Advanced: "Wake on Magic Packet" = Enabled; for wake from shutdown also "Shutdown Wake-On-Lan" = Enabled if listed.
- Use wired Ethernet; Wi-Fi wake is unreliable.
- Windows Fast Startup can block wake from shutdown: Control Panel › Power Options › Choose what the power buttons do › untick "Turn on fast startup".

## Auto-login

After a wake the agent only runs once a user is logged in. For an unattended gaming PC, enable automatic sign-in with Microsoft's Sysinternals **Autologon** tool (stores the password encrypted as an LSA secret). With a Microsoft account, first turn off Settings › Accounts › Sign-in options › "For improved security, only allow Windows Hello sign-in". Only do this if the PC is physically secure.

## How it behaves

- `GET /status`, `GET /games`, `GET /games/{appId}/icon`, `POST /launch`, `POST /install`, `POST /switch` as in the spec; all need `Authorization: Bearer <token>`.
- `/games` entries include `sizeOnDisk` (bytes, when the manifest has it) and `updatePending` (Steam has an update queued).
- `POST /install {appId}` opens Steam's install dialog for the game (`steam://install/<appId>`). It never switches the desk.
- Games: every installed game (`appmanifest_*.acf` in each Steam library folder), with last-played times from the signed-in Steam user's `localconfig.vdf`. Played games that are no longer installed are not listed (Steam doesn't keep their names locally); the Mac gets those from the Steam Web API.
- Icons: from Steam's library cache. Missing icons return 404 and the Mac falls back to the Steam CDN.
- Switch-back: Steam's `HKCU\Software\Valve\Steam\RunningAppID` is polled every second. When it goes from a game to 0 after a launch from the Mac, the agent switches the monitor to `macInput`, then each enabled device to its `macChannel`. Games started on the PC never switch the desk. If no game starts within 3 minutes of a launch request, the request is forgotten.
- DDC goes to the monitor(s) of the primary display, so the shared monitor must be the PC's primary display (Settings › System › Display › Make this my main display).
- Steam UI prompts on the PC (launch-options picker, login, update) can't be answered from the Mac; the Mac reports a 60 s "game didn't start" timeout.
- Some monitors switch input but still report a DDC error. This is harmless if the screen did switch.

## Manual checklist (on the PC)

0. Precondition: the shared monitor is the PC's primary display (Settings › System › Display › Make this my main display), or the switch steps below will not move the right monitor.
1. First run creates `config.json` with the defaults above, shows the "no token" balloon and sets the tooltip to "SteamBar Agent (no token)"; `curl http://<pc-ip>:47830/status` from the Mac returns 401.
2. Starting a second copy shows an "already running" message box and exits.
3. With the token set and Reload Config: `curl -H "Authorization: Bearer <token>" http://<pc-ip>:47830/status` returns `online`, the PC's name, the Ethernet adapter's MAC (matches `getmac /v`), `steamRunning`; while a game runs, `runningAppId`.
4. A wrong token returns 401; so does any path.
5. `/games` lists installed games, most recently played first, with sensible `lastPlayed` values; a game still downloading shows `"installed": false`.
6. `/games/<appId>/icon` returns an image for a recently played game; an unknown app ID returns 404.
7. From the Mac menu, pick a game: Steam starts it on the PC and the Mac switches the desk to the PC.
8. Quit the game: within about a second the monitor switches to the Mac input and the keyboard (and mouse, if enabled) switch to their Mac channel. The balloon says "Desk switched to Mac".
9. Start and quit a game directly on the PC: nothing switches.
10. Tray › Switch Desk to Mac switches monitor and devices. Turn the monitor's DDC/CI off in its OSD and repeat: the balloon reports the display failure and the devices still switch.
11. Change `port`, Reload Config: the agent answers on the new port only. Break the JSON, Reload Config: an error balloon names the problem and the old settings stay in effect.
12. Tray › Start at Login is checked after clicking it; sign out and in: the agent starts. Click again to remove it.
13. Wake-on-LAN: shut the PC down (or sleep it), pick a game on the Mac: the PC wakes, logs in, the agent starts and the game launches.
14. From the Mac's Games window, Install on PC for a game that isn't installed: Steam's install dialog opens on the PC; nothing switches.
15. Installer, both tasks ticked: one admin prompt; afterwards "SteamBar Agent" is in Start menu search and Settings › Apps, `netsh advfirewall firewall show rule name="SteamBar Agent"` lists the rule, Start at Login is checked, the agent starts from the last page, and the Mac connects without a firewall prompt.
16. The tray menu shows "SteamBar Agent version <x.y.z>"; Check for Updates says it's up to date.
17. With an older version installed and a newer release published: Check for Updates shows the balloon and Update to <version>; choosing it closes the agent and within about 10 seconds the new version is running (tray menu shows the new number) with config and Start at Login unchanged.
18. Uninstall from Settings › Apps: the agent stops, the Start menu entry, Start at Login entry and firewall rule are gone (one admin prompt), and answering No to deleting settings keeps `%APPDATA%\SteamBarAgent`.
