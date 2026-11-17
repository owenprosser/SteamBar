# SteamBar

A macOS menu bar app that launches your recently played Steam games on a Windows PC that shares your desk, and hands the desk over with them: the monitor input switches via DDC/CI and your Logitech keyboard and mouse switch Easy-Switch channel via HID++. When the game exits, a small agent on the PC hands the desk back to the Mac.

**Status:** early development. The Mac app works with the Steam Web API; the PC agent and real display/keyboard switching are not built yet (switching is currently logged only).

## Layout

- `mac/` — Swift package: `SteamBar` app, `SteamBarCore` logic, `DeskHardware` switching
- `windows/` — PC agent (coming)
- `docs/` — design spec

## Build (Mac)

Requires macOS 14+, Apple Silicon, Xcode 16+.

```sh
cd mac
swift test          # unit tests
./build.sh          # builds mac/build/SteamBar.app
open build/SteamBar.app
```

The app is ad-hoc signed by default, so macOS asks again for Keychain access after every rebuild. To avoid that, create a self-signed code-signing certificate once (Keychain Access › Certificate Assistant › Create a Certificate…, Certificate Type: Code Signing) and build with `SIGN_IDENTITY="<certificate name>" ./build.sh`; then choose Always Allow once.

## Setup

Open the menu bar icon › Settings…

- **Steam:** Get API Key… opens Steam's key page (any domain name works, e.g. `localhost`; needs a non-limited Steam account). Find My SteamID… opens your account page, which shows your SteamID64. Paste both, then Test.
- **PC:** enter the PC's IP address or name, Generate a token and paste it into the agent's config on the PC, then Connect while the PC is on (this also stores its MAC address for Wake-on-LAN).
- **Display:** the monitor input codes for the Mac and the PC.
- **Devices:** your keyboard and mouse product IDs and their Easy-Switch channel on each machine.

## Manual checklist (Mac app)

1. With Steam configured, the menu lists up to 10 recently played games with icons, newest first.
2. Quit, disconnect from the network, relaunch: the same games and icons still show.
3. With no PC set up, the status line reads "PC: Not set up"; choosing a game shows "Launch failed: …" and a notification.
4. With a host and token but no agent running: status reads "PC: Offline"; Connect reports "Couldn't connect: …".
5. Steam tab: Get API Key… and Find My SteamID… open the right pages in the browser.
6. Generate twice: the second time asks for confirmation. Copy puts the token on the clipboard.
7. Display: choosing Custom… shows a hex field; the value survives reopening Settings.
8. Devices: turning off "Switch with desk" disables that device's fields.
9. "Switch Desk to PC" makes the menu's status line show "Desk switched to PC"; the placeholder log lines show the input code and product IDs in Console.app (subsystem `com.owenprosser.SteamBar`, category `DeskHardware`).
10. Launch at login toggles and survives reopening Settings.
