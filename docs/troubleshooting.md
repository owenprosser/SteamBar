# Troubleshooting

## Testing the hardware with steambar-cli

`steambar-cli` runs the monitor and keyboard switching from the terminal, without the app. It's the quickest way to check your hardware before setting anything else up.

```sh
cd mac
swift build -c release --product steambar-cli
.build/release/steambar-cli ddc-caps                          # monitor capabilities and input codes
.build/release/steambar-cli ddc-get                           # current input
.build/release/steambar-cli ddc-input <value>                 # switch input, e.g. 0x11
.build/release/steambar-cli hid-list                          # connected Logitech devices
.build/release/steambar-cli hid-switch <productID> <channel>  # move a device to channel 1-3
```

Numbers can be decimal or `0x` hex. Input codes vary between monitors, but these are common: `0x0F` DisplayPort 1, `0x10` DisplayPort 2, `0x11` HDMI 1, `0x12` HDMI 2, `0x1B` USB-C. `hid-switch` needs Input Monitoring for whichever terminal app you run it from.

## Common problems

### The monitor doesn't switch

Check DDC/CI is on in the monitor's menu. If `ddc-input` reports `noExternalDisplay`, macOS isn't exposing the monitor for DDC; `ioreg -c DCPAVServiceProxy -r -l | grep Location` should list it as External. If the command succeeds but nothing happens, or you get `i2cWriteFailed`, try a different cable or port (DDC often fails over the built-in HDMI port on M1 Macs) and the other input codes.

### The keyboard or mouse doesn't switch

`hidOpenFailed` means Input Monitoring hasn't been granted, or was granted after the app started; quit and reopen it. If SteamBar is already ticked under Input Monitoring and it still fails, the permission belongs to a differently signed copy (for example, a build from source before installing a release). Click Reset… in Settings › Devices (or run `tccutil reset ListenEvent com.owenprosser.SteamBar`), reopen SteamBar and switch the desk once so macOS lists it again, then turn SteamBar on in System Settings › Privacy & Security › Input Monitoring (the prompt alone leaves it off) and reopen SteamBar. Releases keep the permission across updates after that. `deviceNotFound` means the device isn't connected to this Mac over Bluetooth or the product ID is wrong, so run `hid-list`. `timeout` usually means the device was asleep; press a key and try again. `changeHostUnsupported` means the device doesn't have Easy-Switch.

### The device should have moved but didn't, with no error

The device drops its Bluetooth connection the moment it switches, so SteamBar can't wait for an answer to that last command. Check the channel numbers in Settings › Devices.

### macOS keeps asking for Keychain access

You're running an ad hoc build. Build with `SIGN_IDENTITY` (see the README).

### A copied app won't open or won't get permissions

It's quarantined. Run `xattr -dr com.apple.quarantine SteamBar.app`.

The PC side has its own troubleshooting section in [windows/README.md](../windows/README.md#troubleshooting), covering the firewall and games that don't start.
