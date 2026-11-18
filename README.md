# SteamBar

A macOS menu bar app that launches your recently played Steam games on a Windows PC that shares your desk, and hands the desk over with them: the monitor input switches via DDC/CI and your Logitech keyboard and mouse switch Easy-Switch channel via HID++. When the game exits, a small agent on the PC hands the desk back to the Mac.

**Status:** early development. The Mac app works with the Steam Web API and switches the monitor (DDC/CI) and Logitech devices (HID++) from the Mac; this switching has not yet been verified on real hardware (see Hardware checklist). The PC agent is built (see `windows/README.md`) but has not been run on a real PC yet.

## Layout

- `mac/` — Swift package: `SteamBar` app, `SteamBarCore` logic, `DeskHardware` switching, `steambar-cli` hardware test tool
- `windows/` — PC agent (.NET 10 tray app), see `windows/README.md`
- `docs/` — design spec

## Build (Mac)

Requires macOS 14+, Apple Silicon, Xcode 16+.

```sh
cd mac
swift test          # unit tests
./build.sh          # builds mac/build/SteamBar.app
open build/SteamBar.app
```

The app is ad-hoc signed by default, so macOS asks again for Keychain access after every rebuild. To avoid that, create a self-signed code-signing certificate once (Keychain Access › Certificate Assistant › Create a Certificate…, Certificate Type: Code Signing) and build with `SIGN_IDENTITY="<certificate name>" ./build.sh`; then choose Always Allow once. The same applies to the Input Monitoring permission below.

## Setup

Open the menu bar icon › Settings…

- **Steam:** Get API Key… opens Steam's key page (any domain name works, e.g. `localhost`; needs a non-limited Steam account). Find My SteamID… opens your account page, which shows your SteamID64. Paste both, then Test.
- **PC:** enter the PC's IP address or name and Generate a token. Copy Config (or Save Config…) gives the agent's complete `config.json`, with the token and your Display and Devices settings; paste it into the agent's config on the PC. Then Connect while the PC is on (this also stores its MAC address for Wake-on-LAN).
- **Display:** the monitor input for the Mac and for the PC. SteamBar reads the monitor's model and supported inputs over DDC/CI and marks the one showing now, which is the Mac's.
- **Devices:** your keyboard and mouse and their Easy-Switch channel on each machine. Each Device menu lists the Logitech keyboards (or mice) connected to this Mac over Bluetooth and defaults to the connected one; Other… takes a product ID by hand. Status shows whether the chosen device is connected.

Switching keyboard and mouse needs **Input Monitoring** permission (System Settings › Privacy & Security › Input Monitoring). macOS asks the first time SteamBar switches a device; if you declined, turn SteamBar on in that list.

## steambar-cli

A command-line tool for trying the hardware switching on its own, without the app.

```sh
cd mac
swift build -c release --product steambar-cli
.build/release/steambar-cli ddc-input <value>                 # set monitor input source (VCP 0x60), e.g. 0x0f
.build/release/steambar-cli ddc-get                           # show the monitor's current input source
.build/release/steambar-cli ddc-caps                          # show the monitor's capabilities and input sources
.build/release/steambar-cli hid-list                          # list connected Logitech HID++ devices
.build/release/steambar-cli hid-switch <productID> <channel>  # move a device to Easy-Switch channel 1-3
```

Numbers are decimal or `0x` hex. Common VCP 0x60 input values (vary by monitor): `0x0F` DisplayPort 1, `0x10` DisplayPort 2, `0x11` HDMI 1, `0x12` HDMI 2, `0x1B` USB-C. `hid-switch` needs Input Monitoring for the terminal app you run it from.

To run it on another Mac, copy `mac/.build/release/steambar-cli` across; if macOS refuses to open it, run `xattr -d com.apple.quarantine steambar-cli`.

## Manual checklist (Mac app)

1. With Steam configured, the menu lists up to 10 recently played games with icons, newest first.
2. Quit, disconnect from the network, relaunch: the same games and icons still show.
3. With no PC set up, the status line reads "PC: Not set up"; choosing a game shows "Launch failed: …" and a notification.
4. With a host and token but no agent running: status reads "PC: Offline"; Connect reports "Couldn't connect: …".
5. Steam tab: Get API Key… and Find My SteamID… open the right pages in the browser.
6. Generate twice: the second time asks for confirmation. Copy puts the token on the clipboard.
7. Display: the monitor's model and its inputs are listed, with the Mac's marked "Showing now". Choosing Custom… shows a hex field; the value survives reopening Settings.
8. Devices: turning off "Switch with desk" disables that device's fields.
9. Devices: with the keyboard connected, the Keyboard menu selects it and Status shows its name, product ID and "Connected"; turn it off and within a few seconds Status shows "Not connected".
10. On a Mac with no external display, "Switch Desk to PC" shows a status starting "Desk switch incomplete — Display: No external display found." (followed by a failure per enabled device that isn't connected) and a notification, and the menu stays responsive.
11. A fully successful desk switch makes the menu's status line show "Desk switched to PC".
12. Launch at login toggles and survives reopening Settings.

The development-only `LoggingDisplaySwitcher` and `LoggingHostSwitcher` (not used by the app) log to Console.app under subsystem `com.owenprosser.SteamBar`, category `DeskHardware`.

## Hardware checklist

Run on the Mac connected to the shared monitor (the desk Mac mini), with the keyboard and mouse connected to it over Bluetooth. Note the results; don't commit them.

1. `steambar-cli ddc-input <PC input value>` — the monitor switches to the PC. Switch it back with the monitor's buttons (or the PC agent, once built).
2. `steambar-cli hid-list` — the keyboard and mouse are listed with their product IDs.
3. `steambar-cli hid-switch <keyboard productID> <PC channel>` — the keyboard moves to the PC. Press its Mac Easy-Switch key to come back.
4. Same for the mouse.
5. In the app's Settings, enter the values from steps 1–4 (the Device menus pick up the product IDs), then "Switch Desk to PC" — monitor, keyboard and mouse all move to the PC; macOS asks for Input Monitoring the first time.
6. Launch a game from the menu with the PC agent running — the desk switches once the game is running.

Record for the PC agent's config: monitor model, Mac mini port and cable, Mac and PC input values, and each device's product ID and Mac/PC channels.

### Troubleshooting

- `noExternalDisplay`: the monitor isn't visible as an external `DCPAVServiceProxy`. Check `ioreg -c DCPAVServiceProxy -r -l | grep Location`.
- The command succeeds but the monitor doesn't switch: DDC over the built-in HDMI port doesn't work on some Apple Silicon Macs (notably the M1 Mac mini and other early models); use USB-C/DisplayPort to the monitor if you can. Also check that DDC/CI is enabled in the monitor's menu and try the other input codes from the list above, since codes vary by monitor.
- `hidOpenFailed`: grant Input Monitoring (System Settings › Privacy & Security) to the terminal app running `steambar-cli`, or to SteamBar. After an ad-hoc rebuild of the app, remove and re-add it in that list.
- `deviceNotFound`: the device isn't connected to this Mac over Bluetooth, or the product ID is wrong; run `hid-list`. Devices on a Unifying/Bolt USB receiver aren't supported.
- `timeout` from `hid-switch`: the device didn't answer HID++ on device index `0xFF` (direct Bluetooth) or on the automatic retry with `0x00`. Make sure the device is awake and connected to this Mac, then try again.
- `hidWriteFailed`: the initial HID++ request couldn't be sent to the device. Check it's connected and Input Monitoring is granted. The final Change Host write is not reported: the device drops the Bluetooth link as it switches, so a failed or unacknowledged write there is logged (subsystem `com.owenprosser.SteamBar`, category `DeskHardware`) and ignored. If the device doesn't move, no error is printed for that step; check the Easy-Switch channel number.
- `hidppError`: the device rejected the HID++ request; the code is in the message. Re-run, and check that the product ID is the right device.
- `invalidChannel`: the Easy-Switch channel must be 1, 2 or 3.
- `i2cWriteFailed`: the monitor rejected the DDC command. Enable DDC/CI in the monitor's menu; over the built-in HDMI port on some Macs DDC doesn't work, so try USB-C/DisplayPort.
- `hidOpenFailed` persists after granting Input Monitoring: quit and relaunch SteamBar (or reopen Terminal for the CLI), since the permission applies to new processes.
- An app copied from another Mac is quarantined and may not launch or get permissions: run `xattr -dr com.apple.quarantine SteamBar.app`.
- `changeHostUnsupported`: the device has no Easy-Switch (HID++ feature 0x1814).
