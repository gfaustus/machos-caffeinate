# KeepAlive

KeepAlive is a native macOS menu-bar app for controlling and inspecting sleep prevention. It wraps the system `caffeinate` utility and can also change the charger sleep timer with macOS administrator authorization.

## Features

- Runs `/usr/bin/caffeinate` with any combination of `-d`, `-i`, `-m`, `-s`, and `-u`.
- Supports indefinite, 5/15/30 minute, and 1/2/4/8 hour durations.
- Shows system-wide assertion status from `pmset -g assertions`, including Caffeinate processes started outside KeepAlive.
- Distinguishes a Caffeinate process owned by KeepAlive from other active processes.
- Shows the live charger sleep timer from `pmset -g custom`.
- Uses the standard macOS administrator prompt for `pmset -c sleep 0` and `pmset -c sleep 1`.
- Registers the signed app with macOS as a login item from the **Launch at Login** menu control.
- Refreshes status every two seconds and whenever the menu opens or an action completes.

The app does not store an authoritative active/inactive state. Its indicators are rebuilt from current `pmset` output. The child process reference is retained only so KeepAlive can stop the Caffeinate process it started.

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