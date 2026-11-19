# SteamBar — Design

**Date:** 2026-11-17
**Status:** Approved

## Summary

SteamBar is a macOS menu bar app that lists recently played Steam games from a Windows PC and launches one on that PC. Launching also hands the shared desk over to the PC: the monitor input is switched via DDC/CI and the Logitech keyboard and mouse are switched to their PC Easy-Switch channel via HID++. When the game exits, a companion agent on the PC hands the desk back to the Mac.

## Setup assumptions

- One monitor shared by a Mac (Apple Silicon) and a Windows PC on different inputs.
- Logitech MX Keys keyboard and a Logitech mouse, each paired over Bluetooth to both machines on separate Easy-Switch channels.
- Both machines on the same LAN. The PC may be asleep or powered off; it supports Wake-on-LAN and logs a user in automatically so the agent starts.

## Constraints that shape the design

- Many monitors only accept DDC/CI commands on the **active** input, so only the machine currently shown can reliably switch the display away.
- HID++ "Change Host" is sent over the device's **current** connection, so only the machine the keyboard/mouse is connected to can switch it.

Therefore the design is symmetric: **the machine that currently owns the desk hands it off**. The Mac switches to the PC on launch; the PC agent switches back to the Mac on game exit. Orchestrating from only one side is not viable.

## UI

Only standard SwiftUI/AppKit controls; no custom visual design.

- `MenuBarExtra` with `.menu` style (native menu):
  - Up to 10 recently played games, most recent first: `Button` with `Label(name, image:)`, icon scaled to 16 pt.
  - Empty state: disabled "No games — check Settings" item.
  - Divider.
  - Status line, e.g. "PC: Online", "PC: Offline", "Launching Hades II…", "Launch failed: …".
  - "Switch Desk to PC", "Refresh".
  - Divider.
  - "Settings…" (⌘,), "Quit SteamBar" (⌘Q).
- Game icons: Steam CDN icon (`img_icon_url` from the Web API) or the agent's `/games/{appId}/icon`; cached in `~/Library/Caches/SteamBar/icons/` so they show while the PC is off.
- Settings window: `Settings` scene with a `TabView`, one `Form` per tab:
  - **PC** — host (IP address or name, e.g. `gaming-pc.local`), port (default 47830), agent token (read-only, with Generate and Copy buttons; 32 random bytes, base64url), Connect button. A successful Connect shows the PC's hostname and stores the MAC address the agent reports for Wake-on-LAN; the MAC is shown read-only with an Edit override.
  - **Steam** — Web API key (`SecureField`), SteamID64, "Get API Key…" button (opens steamcommunity.com/dev/apikey), "Find My SteamID…" button (opens store.steampowered.com/account/), Test button.
  - **Display** — Mac input and PC input `Picker`s with presets DisplayPort 1 (0x0F), DisplayPort 2 (0x10), HDMI 1 (0x11), HDMI 2 (0x12), USB-C (0x1B), and Custom… (hex `TextField`).
  - **Devices** — keyboard and mouse sections: Enabled toggle, product ID (hex `TextField`), Mac channel and PC channel `Picker`s (1–3). A Detect button lists the Logitech HID++ devices currently connected to this Mac and fills in the product ID.
  - **General** — Launch at login (`SMAppService`).
- Failures also posted via `UserNotifications`.

## Components

### macOS app (`mac/`, SwiftPM)

- **SteamBar** (app target): `MenuBarExtra`, Settings window.
- **SteamBarCore** (library):
  - `GameLibrary` — merges the agent's game list (primary) with the Steam Web API `IPlayerService/GetOwnedGames` with `include_appinfo=1` (fallback, used when the PC is offline or to fill gaps; chosen over `GetRecentlyPlayedGames` because it returns `rtime_last_played`). Caches the merged list and icons to disk so the menu works while the PC is off.
  - `AgentClient` — HTTP+JSON client for the agent.
  - `WakeOnLAN` — builds and sends the magic packet.
  - `DeskController` — launch state machine (see Launch flow).
  - `Settings` — config model; secrets (agent token, Steam API key) stored in Keychain.
- **DeskHardware** (library):
  - `DisplaySwitcher` — sets VCP 0x60 (input source) via `IOAVService` (Apple Silicon DDC path).
  - `LogitechSwitcher` — sends HID++ 2.0 Change Host (feature 0x1814) via `IOHIDManager` to configured devices.
- Hardware and network sit behind protocols (`DisplaySwitching`, `HostSwitching`, `AgentAPI`) so logic is testable with fakes.

### Windows agent (`windows/`, .NET 10 LTS)

- **SteamBarAgent** — tray app started at user login; hosts the HTTP API (Kestrel minimal API); tray menu with "Switch Desk to Mac", "Start at Login" (HKCU Run key), "Open Config", "Reload Config" and "Quit".
- **SteamBarAgent.Core**:
  - Game list from local Steam data: `LastPlayed` in `userdata/<id>/config/localconfig.vdf` and installed games from `steamapps/appmanifest_*.acf` across all library folders (`libraryfolders.vdf`). Icons from the Steam library cache.
  - Launch via `steam://rungameid/<appId>`.
  - Game watcher polling `HKCU\Software\Valve\Steam\RunningAppID` once a second (Steam's own running-game flag; no process-based fallback).
  - Switch-back: DDC via dxva2 `SetVCPFeature` (VCP 0x60) and HID++ Change Host to the Mac channels.

## Agent HTTP API

Default port 47830. All requests require `Authorization: Bearer <token>`. LAN only; the host is configured explicitly in Settings (no discovery).

| Method | Path | Result |
|---|---|---|
| GET | `/status` | `{ online, hostname, macAddress, steamRunning, runningAppId? }` — `macAddress` is that of the adapter that served the request |
| GET | `/games` | `[{ appId, name, lastPlayed, installed, sizeOnDisk?, updatePending }]` — installed games only (those with an app manifest); `lastPlayed` in Unix seconds, 0 if never played; `sizeOnDisk` in bytes, omitted when unknown |
| GET | `/games/{appId}/icon` | Image bytes from Steam's library cache (usually JPEG, with matching Content-Type); 404 if none |
| POST | `/launch` `{ appId }` | 202; sets the launched-from-Mac flag |
| POST | `/install` `{ appId }` | 202; opens Steam's install dialog (`steam://install/<appId>`); never switches the desk |
| POST | `/switch` `{ to: "mac" \| "pc" }` | Manual desk switch performed by the agent; 200 `{switched, failures}`, 500 if any step failed, 400 for a bad `to` |

## Launch flow (Mac)

1. User picks a game.
2. If `/status` is unreachable: send Wake-on-LAN, poll `/status` every 2 s, time out after 90 s.
3. `POST /launch`.
4. Poll `/status` until `runningAppId == appId`; time out after 60 s.
5. Switch the display to the PC input, then switch keyboard and mouse to their PC channels.

The desk only switches once the game is confirmed running, so a failed launch leaves the user on the Mac.

## Exit flow (agent)

When `RunningAppID` changes from non-zero to 0 and the launched-from-Mac flag is set:

1. Switch the display to the Mac input.
2. Switch keyboard and mouse to their Mac channels.
3. Clear the flag.

Games started directly on the PC never trigger a switch-back. The launched-from-Mac flag expires if no game starts within 3 minutes, so a failed launch cannot later switch away from a game started on the PC.

## Manual switching

- Mac menu: "Switch Desk to PC" (performed by the Mac).
- Agent tray: "Switch Desk to Mac" (performed by the agent).

## Error handling

- Wake, launch, or running-confirmation timeout: notify, update the status line, perform no switch.
- Display and device switches are independent steps: a DDC failure is reported but HID++ is still attempted, and vice versa.
- Agent unreachable when the menu opens: show cached games and "PC: Offline"; picking a game still works (triggers Wake-on-LAN).
- Steam API key or SteamID not configured: Web API fallback is skipped silently.

## Configuration

Mac Settings:
- Agent host (IP or name), port, agent token (generated on the Mac, pasted into the agent's config); PC MAC address detected from `/status` on Connect, editable
- Steam Web API key, SteamID64
- Monitor input codes for Mac and PC (VCP 0x60 values)
- Per device (keyboard, mouse): enabled, product ID, Mac channel, PC channel
- Launch at login

Secrets (agent token, Steam API key) are stored in the Keychain; everything else in `UserDefaults`.

Wake-on-LAN needs the MAC address, so the PC must be on for the first Connect.

Agent: JSON config file `%APPDATA%\SteamBarAgent\config.json` with token (pasted from the Mac), port, monitor input codes (Mac and PC), and per-device product ID and channels. Created with defaults on first run; requests are rejected until a token is set.

No secrets or machine-specific values are committed to the repository.

## Repository layout

```
SteamBar/
├── mac/
│   ├── Package.swift
│   ├── Sources/SteamBar/
│   ├── Sources/SteamBarCore/
│   ├── Sources/DeskHardware/
│   └── Tests/SteamBarCoreTests/
├── windows/
│   ├── SteamBarAgent.sln
│   ├── SteamBarAgent/
│   ├── SteamBarAgent.Core/
│   └── SteamBarAgent.Tests/
├── docs/superpowers/specs/
└── README.md
```

Implementation plans live in `docs/superpowers/plans/` and are git-ignored.

## Testing

- Unit tests (Swift Testing on the Mac, xUnit on Windows) for pure logic: VDF/ACF parsing from fixture files, game list merge, the launch state machine including each timeout, the switch-back rule, HID++ packet construction, and Wake-on-LAN packet bytes.
- Hardware and network behind protocols, replaced with fakes in tests.
- Real DDC, HID++, and end-to-end behaviour verified with a manual checklist in the README.

## Build order

The developer is away from the desk hardware, so:

1. Mac menu bar app, using the Steam Web API for real data, the real agent HTTP client, and logging placeholder display/keyboard switchers.
2. Windows agent and the real DDC/HID++ implementations on both sides, written without hardware.
3. Hardware verification on the desk (below).

## Hardware verification

Once back at the desk, confirm on the actual hardware:

1. The monitor accepts VCP 0x60 input changes from the Mac (`IOAVService`) and from the PC (dxva2), and record the input codes.
2. MX Keys and the mouse accept HID++ Change Host over Bluetooth from macOS and from Windows.

## Out of scope

- Global keyboard shortcuts.
- Service discovery (Bonjour/mDNS).
- Multiple PCs or monitors.
- Non-Steam launchers.
