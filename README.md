<h1 align="center">
  <img src="assets/readme-banner.png" width="100%" alt="SteamBar: launch Steam games on your Windows gaming PC from the Mac menu bar. Your monitor, keyboard and mouse follow, and come back when you quit.">
</h1>

A Mac menu bar app for a desk where a Mac and a Windows gaming PC share one monitor and a Logitech keyboard and mouse.

Pick a Steam game from the menu and SteamBar wakes the PC, starts the game, then switches the monitor input and the keyboard and mouse over to the PC. When you quit the game, a small agent on the PC switches everything back to the Mac.

It's a software KVM switch built around Steam: no KVM box or USB switch, and no game streaming, so the game runs on the PC at full quality while you share one monitor between Mac and PC. The monitor input switches over DDC/CI, the keyboard and mouse use Logitech Easy-Switch (HID++), and the PC wakes with Wake-on-LAN.

## Download

<!-- downloads:start -->
| | Download | Version |
|---|---|---|
| **Mac** (macOS 14 or later) | [SteamBar-1.0.2.zip](https://github.com/owenprosser/SteamBar/releases/download/mac-v1.0.2/SteamBar-1.0.2.zip) | [1.0.2](https://github.com/owenprosser/SteamBar/releases/tag/mac-v1.0.2) |
| **Windows agent** (Windows 10/11, 64-bit) | [SteamBarAgentSetup-1.0.1.exe](https://github.com/owenprosser/SteamBar/releases/download/agent-v1.0.1/SteamBarAgentSetup-1.0.1.exe) · [portable zip](https://github.com/owenprosser/SteamBar/releases/download/agent-v1.0.1/SteamBarAgent-1.0.1-portable.zip) | [1.0.1](https://github.com/owenprosser/SteamBar/releases/tag/agent-v1.0.1) |
<!-- downloads:end -->

Both update themselves after that. See [Install](#install) for first-launch steps.

<p align="center">
  <img src="assets/demo.webp" width="800" alt="Animation: SteamBar's menu starts a game, wakes the PC and switches the monitor, keyboard and mouse to it; quitting the game makes the PC agent switch them back to the Mac">
</p>

## Game browser

Browse Games (⌘B) opens your whole Steam library in a window. Search and sort the list, then pick a game to see its playtime, your latest achievements and its store details. Play it from there, or install it on the PC if it isn't there yet.

<p align="center">
  <img src="assets/game-browser.webp" width="800" alt="The Games window: a searchable list of Steam games on the left, and Red Dead Redemption 2 on the right with its artwork, Play and Store Page buttons, playtime stats and Unlocked and Locked achievements">
</p>

## Requirements

- Apple Silicon Mac, macOS 14 or later
- Windows PC with Steam on the same network (wired Ethernet for Wake-on-LAN)
- A monitor with DDC/CI turned on
- Logitech Easy-Switch keyboard and/or mouse paired to both machines over Bluetooth (USB receivers aren't supported)

## Install

Get both from [Download](#download) above.

- **Mac:** unzip `SteamBar-<version>.zip` and move SteamBar to Applications. SteamBar isn't notarized by Apple, so the first time you open it macOS says it can't verify the app: open System Settings › Privacy & Security and click **Open Anyway**. After that it updates itself (see below).
- **PC:** run `SteamBarAgentSetup-<version>.exe` and follow [windows/README.md](windows/README.md).

### Updates

The Mac app checks for updates daily with [Sparkle](https://sparkle-project.org) and offers new versions in its menu (**Update to <version>…**), or straight away with **Check for Updates…** in the menu or Settings › General. Updates are signed, and installed copies keep their Keychain and Input Monitoring permissions. The Windows agent updates from its tray menu.

### Building from source

Build the Mac app with Xcode 16 or later:

```sh
git clone https://github.com/owenprosser/SteamBar.git
cd SteamBar/mac
./build.sh
open build/SteamBar.app
```

Local builds are version 0.0.0 and don't check for updates by themselves. Ad hoc builds lose their Keychain and Input Monitoring permissions on every rebuild. To keep them, sign with a self-signed code signing certificate: `SIGN_IDENTITY="<certificate name>" ./build.sh`.

### Releasing

Push `mac-v<x.y.z>` and `agent-v<x.y.z>` tags. `.github/workflows/mac-release.yml` builds and signs the app, publishes the release and adds it to the Sparkle appcast on the `appcast` branch; `.github/workflows/agent-release.yml` does the same for the Windows agent's installer (see [windows/README.md](windows/README.md#releasing)). Each also updates the [Download](#download) table at the top of this README. The Mac signing certificate ("SteamBar Release") and the Sparkle update key are kept in GitHub Actions secrets and in the maintainer's login keychain; losing either means users have to reinstall by hand.

## Setup

Open Settings from the menu bar icon:

1. Steam: add your Web API key and SteamID64. The buttons open the pages where you'll find both.
2. Display: choose the PC's monitor input.
3. Devices: choose your keyboard and mouse and their Easy-Switch channel on each machine.
4. PC: enter the PC's address, press Generate, then Copy Config and paste it into the agent's config on the PC. Press Connect while the PC is on.

macOS asks for Input Monitoring the first time SteamBar switches a device.

If something doesn't switch, see [docs/troubleshooting.md](docs/troubleshooting.md).

## Contributing

Issues and pull requests are welcome, especially from people with different monitors and Logitech devices. Run the tests with `swift test` in `mac/` and `dotnet test` in `windows/`.

## License

MIT. See [LICENSE](LICENSE).
