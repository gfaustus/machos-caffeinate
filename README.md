# KeepAlive

KeepAlive is a native macOS menu-bar app for controlling and inspecting sleep prevention. It wraps the system `caffeinate` utility and can also change the charger sleep timer with macOS administrator authorization.

## Features

- Runs `/usr/bin/caffeinate` with any combination of `-d`, `-i`, `-m`, `-s`, and `-u`.
- Supports indefinite, 5/15/30 minute, and 1/2/4/8 hour durations.
- Keeps the Mac awake while the display sleeps on its normal timer, and remembers your Caffeinate assertion choices between launches.
- Turns the display off immediately with **Sleep Display Now** (`pmset displaysleepnow`).
- Shows system-wide assertion status from `pmset -g assertions`, including Caffeinate processes started outside KeepAlive.
- Distinguishes a Caffeinate process owned by KeepAlive from other active processes.
- Shows the live charger sleep timer from `pmset -g custom`.
- Uses the standard macOS administrator prompt for `pmset -c sleep 0` and `pmset -c sleep 1`.
- Registers the signed app with macOS as a login item from the **Launch at Login** menu control.
- Refreshes status every two seconds and whenever the menu opens or an action completes.

The app does not store an authoritative active/inactive state. Its indicators are rebuilt from current `pmset` output. The child process reference is retained only so KeepAlive can stop the Caffeinate process it started.

## Menu layout

The menu is grouped into labelled sections:

- **Keep Awake**: start or stop this app's Caffeinate session and choose its assertions.
- **Display**: **Allow Display Sleep** and **Sleep Display Now**.
- **System Sleep (Admin)**: the charger sleep timer and the lid closed override.

## Let the display sleep while the Mac stays awake

KeepAlive starts Caffeinate with `-i` by default, so the Mac stays awake and the display sleeps on its normal timer. **Allow Display Sleep** is checked in this mode. Uncheck it to add `-d` and keep the screen on as well. Checking it clears both `-d` and `-u`, since `-u` also wakes the display. Changes apply immediately to a running session and keep its remaining time. Choose **Sleep Display Now** to turn the screen off right away while your work keeps running.

## Keep Wi-Fi connected with the lid closed

Connect your Mac to the hotspot, then choose **Keep Awake With Lid Closed (Admin)** and approve the macOS prompt. This turns on the system sleep override on battery and charger so Wi-Fi can stay connected while the lid is closed. The checkmark reflects `SleepDisabled` from `pmset -g live`. Use this control for lid closure and the charger timer for idle sleep.

The override persists when KeepAlive quits and increases battery use. Turn it off before putting the Mac in a bag or when you want normal sleep again. To restore normal sleep from Terminal, run `sudo pmset -a disablesleep 0`. Keep the hotspot active on the phone as well, since it controls its own connection policy.

To check your setup, start `ping --apple-time -n -i 5 1.1.1.1` while connected to the hotspot. Close the lid for longer than your usual disconnect interval, then reopen it and check that replies continued at roughly five second intervals. Repeat on battery and charger if you use both.

## Build and install

Requires macOS 13 or later and the Xcode command-line tools.

To create a drag-and-drop disk image:

```sh
make test
make dmg
open "dist/KeepAlive-1.0.0.dmg"
```

Drag **KeepAlive** onto the **Applications** shortcut in the disk image, then open it from `/Applications`.

To install directly from the source tree instead:

```sh
make test
make install
open "/Applications/KeepAlive.app"
```

After opening KeepAlive, choose **Launch at Login** from its menu-bar menu. The checkmark is read from macOS `SMAppService` state, not from app preferences. If macOS reports that approval is required, the menu item opens **System Settings > General > Login Items** so you can allow it.

The `pmset -c sleep 0` charger setting is already persistent at the system level until it is changed back with `pmset -c sleep 1`. A running Caffeinate assertion is process-scoped and intentionally ends when KeepAlive quits or the Mac restarts; launching KeepAlive at login does not silently recreate a previous assertion.

The build script selects the first code-signing identity in your login keychain because `SMAppService` does not accept an ad-hoc signed app for Launch at Login. Override it when needed:

```sh
CODE_SIGN_IDENTITY="Apple Development: name@example.com (XXXXXXXXXX)" make install
```

A distributable release should be signed with a Developer ID certificate and notarized.

## Remove

```sh
make uninstall
```