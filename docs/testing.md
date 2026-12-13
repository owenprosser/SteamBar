# Testing SteamBar

Unit tests cover the logic on both sides:

```sh
cd mac && swift test
cd windows && dotnet test SteamBarAgent.sln
```

The checklists below cover what unit tests can't: the menu, Settings, and the real monitor and Logitech devices. The PC side has its own checklist in [windows/README.md](../windows/README.md#manual-checklist-on-the-pc).

## Mac app

1. With Steam configured, the menu lists up to 10 recently played games with icons, newest first.
2. Quit, disconnect from the network, relaunch: the same games and icons still show.
3. With no PC set up, the status line reads "PC: Not set up"; choosing a game shows "Launch failed: …" and a notification.
4. With a host and token but no agent running: status reads "PC: Offline"; Connect reports "Couldn't connect: …".
5. Steam tab: Get API Key and Find My SteamID open the right pages in the browser.
6. Generate twice: the second time asks for confirmation. Copy puts the token on the clipboard.
7. Display: the monitor's model and its inputs are listed, with the Mac's marked "Showing now". Choosing Custom… shows a hex field; the value survives reopening Settings.
8. Devices: turning off "Switch with desk" disables that device's fields.
9. Devices: with the keyboard connected, the Keyboard menu selects it and Status shows its name, product ID and "Connected"; turn it off and within a few seconds Status shows "Not connected".
10. Launch at login toggles and survives reopening Settings.
11. Browse Games (⌘B) opens the Games window with the first game selected; the app shows in the Dock and ⌘-Tab until the window closes.
12. Search ignores case and accents; Show › Installed lists only games the PC reported as installed; each Sort option reorders the list.
13. A game with achievements shows "X of Y", a progress bar and each achievement with icon, date and rarity; locked hidden ones read "Hidden achievement". A game without achievements has no Achievements section.
14. With the Steam API key removed, Achievements reads "Add your Steam API key in Settings to see achievements." and About still loads.
15. Disconnect from the network: games viewed before still show their details; others show "Couldn't load …" lines.
16. A game not installed on the PC shows Install on PC; clicking it opens Steam's install dialog on the PC and the status reads "Install started on PC — confirm in Steam on the PC." The desk doesn't switch.

The development-only `LoggingDisplaySwitcher` and `LoggingHostSwitcher` (not used by the app) log to Console.app under subsystem `com.owenprosser.SteamBar`, category `DeskHardware`.
17. Quit SteamBar with the Games window open, relaunch, and log in with Launch at login on: the Games window does not open by itself and no Dock icon appears.
18. Leave a game's page open in the Games window while playing it on the PC: a new unlock appears within about two minutes, without reloading the page.
19. On a Mac with no external display, "Switch Desk to PC" shows a status starting "Desk switch incomplete — Display: No external display found." (followed by a failure per enabled device that isn't connected) and a notification, and the menu stays responsive.
20. A fully successful "Switch Desk to PC" makes the menu's status line show "Desk switched to PC".
21. Settings › General shows the version ("Development build" for local builds) and the "Check for updates automatically" toggle, which survives reopening Settings.
22. Releases: with an older release installed and a newer `mac-v…` release published, Check for Updates… (menu or Settings) shows Sparkle's window with the new version; Install Update replaces the app and relaunches it, and SteamBar still has its Keychain items (no prompt) and Input Monitoring.
23. With automatic checks on and a newer release published, within a day the menu gains "Update to <version>…" at the top; choosing it opens Sparkle's window in front.
24. Settings › Devices with the keyboard switching on: no warning while Input Monitoring is granted. Turn SteamBar off under Input Monitoring (choose Later when asked to reopen): within a few seconds the tab shows "Input Monitoring is off for SteamBar" with Open Input Monitoring Settings and Reset…; turning it back on removes the warning.

## Hardware

Run on the Mac connected to the shared monitor, with the keyboard and mouse connected to it over Bluetooth.

1. `steambar-cli ddc-input <PC input value>`: the monitor switches to the PC. Switch it back with the monitor's buttons or the PC agent.
2. `steambar-cli hid-list`: the keyboard and mouse are listed with their product IDs.
3. `steambar-cli hid-switch <keyboard productID> <PC channel>`: the keyboard moves to the PC. Press its Mac Easy-Switch key to come back.
4. Same for the mouse.
5. In the app's Settings, enter the values from steps 1–4 (the Device menus pick up the product IDs), then launch a game from the menu: once it is running, monitor, keyboard and mouse all move to the PC. macOS asks for Input Monitoring the first time.
