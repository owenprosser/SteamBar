<p align="center">
  <img src="assets/AppIcon.png" width="128" alt="SteamBar icon">
</p>

# SteamBar

A Mac menu bar app for a desk where a Mac and a Windows gaming PC share one monitor and a Logitech keyboard and mouse.

Pick a Steam game from the menu and SteamBar wakes the PC, starts the game, then switches the monitor input and the keyboard and mouse over to the PC. When you quit the game, a small agent on the PC switches everything back to the Mac.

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

There are no downloads yet. Build the Mac app with Xcode 16 or later:

```sh
git clone https://github.com/owenprosser/SteamBar.git
cd SteamBar/mac
./build.sh
open build/SteamBar.app
```

Then install the PC agent with the installer from [Releases](https://github.com/owenprosser/SteamBar/releases) (or build it), following [windows/README.md](windows/README.md).

Ad hoc builds lose their Keychain and Input Monitoring permissions on every rebuild. To keep them, sign with a self-signed code signing certificate: `SIGN_IDENTITY="<certificate name>" ./build.sh`.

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
