# MacTool

A small native macOS menu bar app that stops a few system shortcuts and behaviors from getting in your way. It lives only in the menu bar and has no Dock icon.

- [Features](#features)
- [Requirements](#requirements)
- [Build and install](#build-and-install)
- [Grant permission](#grant-permission)
- [Update](#update)
- [Uninstall](#uninstall)
- [Privacy](#privacy)
- [Limitations](#limitations)
- [Development](#development)

## Features

Click the padlock icon in the menu bar to open the settings. Every feature has its own switch, and changes apply immediately.

### Block Ctrl + Click

macOS treats Ctrl + left click as a right click. MacTool can change that in two ways:

| Mode | Result |
|---|---|
| **Normal Click** (default) | Ctrl + click acts as an ordinary left click |
| **Ignore Click** | Ctrl + click does nothing |

Real right clicks and two-finger clicks are not affected.

### Block Cmd + Q and Cmd + W

Prevents quitting an app or closing a window or tab by accident. Each shortcut has its own switch, and they share one mode:

| Mode | Result |
|---|---|
| **Press Twice** (default) | The first press is ignored. A second press within 1 second goes through. Holding the keys does not count as a second press |
| **Always Block** | The shortcut never goes through |

Only the exact shortcuts are blocked. Combinations with Shift, Option or Control, such as Cmd + Shift + W, still work, and so do the Quit and Close menu commands.

#### Choose where the shortcuts are blocked

- **All Apps** (default): everywhere.
- **Selected Apps**: only in the apps on your list. Each app has its own **Q** and **W** buttons, so you can block both in a messenger but only Cmd + Q in a browser. If the list is empty, nothing is blocked.

Use **Add App** to fill the list:

- **Running Apps**: apps that are running now, wherever they were started from.
- **Background Apps**: running apps without a Dock icon.
- **Choose File…**: any app or executable on disk.

#### Block a program only when a specific launcher started it

Some programs are started by another program. For example, a game launcher starts `java`. You can block the shortcuts in that `java` without affecting any other Java program:

1. Start MacTool, then the launcher, then the game.
2. Open **Add App → Running Apps → java**.
3. Choose **Only When Launched by _launcher name_**.

The rule keeps working after the launcher closes. Choose **Always** instead to match the program no matter what started it.

### Pin Dock to Display

With several displays, macOS moves the Dock when you push the cursor against the bottom edge of another display. MacTool keeps it on the display you choose:

- The cursor stops 3 points above the bottom edge of the other displays, so the Dock is not pulled there.
- If the Dock is on the wrong display, MacTool moves it back. The cursor jumps briefly while this happens.
- You can still move the cursor to a display positioned below another one.

### Launch at Login

Starts MacTool when you log in. Move the app to `/Applications` before turning this on.

## Requirements

- macOS 14 or later. So far it has been tested only on macOS 27 with Apple silicon.
- Xcode 16 or later, to build the app. It is free on the Mac App Store.

There is no prebuilt download, and the project has no third-party dependencies.

## Build and install

1. Install Xcode, open it once and let it finish installing its components. If the command line tools point elsewhere, select Xcode:

   ```sh
   sudo xcode-select -s /Applications/Xcode.app
   ```

2. Recommended: create a free signing certificate, so that macOS remembers the permission after you rebuild the app. In Xcode, open **Settings → Accounts**, add your Apple Account, then choose **Manage Certificates → + → Apple Development**.

3. Download, build and install:

   ```sh
   git clone https://github.com/sivertillia/MacTool.git
   cd MacTool
   Scripts/install.sh
   ```

`Scripts/install.sh` builds the app, puts it in `/Applications`, replacing any previous version, and starts it. To only build the app, run `Scripts/build.sh`; the result is `build/MacTool.app`.

The app is signed with the first valid certificate found. To use another one, pass its name or hash:

```sh
security find-identity -v -p codesigning
SIGN_IDENTITY="Apple Development: Your Name (TEAMID)" Scripts/install.sh
```

Without a certificate the app is signed ad hoc. It still works on your Mac, but you have to grant the permission again after every rebuild.

## Grant permission

MacTool needs Accessibility access to intercept mouse and keyboard events. Nothing is blocked until you grant it.

1. Open **System Settings → Privacy & Security → Accessibility**, or click **Open Settings** in the MacTool panel.
2. Turn on **MacTool**. If it is not listed, click **+** and choose it from `/Applications`.
3. On macOS 27, choose **Override System Protections** and confirm the warnings. MacTool works across the whole system, so access limited to chosen apps is not expected to be enough.

MacTool notices the permission within a few seconds, with no restart needed.

This is a broad permission, and the macOS warning lists everything an app with this access could do. See [Privacy](#privacy) for what MacTool does with it.

## Update

```sh
git pull
Scripts/install.sh
```

If blocking stops working after an update, remove MacTool from the Accessibility list and add it again.

## Uninstall

1. Turn off **Launch at Login** and click **Quit** in the MacTool panel.
2. Remove MacTool from the Accessibility list.
3. Delete the app and its settings:

   ```sh
   rm -rf /Applications/MacTool.app
   defaults delete dev.jestos.mactool
   ```

## Privacy

- Key presses pass through MacTool so that it can recognize Cmd + Q and Cmd + W. They are never stored or logged.
- MacTool makes no network requests and collects no analytics.
- It looks at running apps and the processes that started them to apply your rules, and reads the position of the Dock.
- Only your settings are saved, in the standard macOS preferences on your Mac.

## Limitations

- **Password fields:** while macOS secure input is active, MacTool may not see key presses, so Cmd + Q and Cmd + W may not be blocked.
- **Keyboard layout:** the shortcuts are recognized by the physical position of Q and W on a QWERTY keyboard. On layouts such as AZERTY or Dvorak, other keys are affected.
- **Dock position:** pinning works only when the Dock is at the bottom of the screen.
- **Full-screen apps:** if a full-screen app hides the Dock on another display, MacTool cannot move it right away. It tries again when you switch spaces or leave full screen.
- **Launchers:** if a launcher closes before MacTool starts, or starts a program through macOS itself, MacTool may not know which launcher started it.

If the mouse or keyboard ever misbehaves, quit MacTool from its panel or run `pkill -x MacTool` in Terminal.

## Development

```sh
swift test
```

| Path | Contents |
|---|---|
| `Sources/MacTool/EventTap.swift` | Mouse and keyboard event handling |
| `Sources/MacTool/KeyFilter.swift` | Cmd + Q and Cmd + W logic |
| `Sources/MacTool/AppRule.swift`, `Launcher.swift` | App and launcher rules |
| `Sources/MacTool/DockController.swift`, `Displays.swift` | Dock position and displays |
| `Sources/MacTool/AppModel.swift` | Settings and app state |
| `Sources/MacTool/PanelView.swift` | Menu bar panel |
| `Scripts/build.sh` | Builds and signs `build/MacTool.app` |
| `Scripts/install.sh` | Builds the app, installs it in `/Applications` and starts it |
| `Scripts/icon` | Draws the app icon |

To redraw the icon, delete `Resources/AppIcon.icns` and run `Scripts/build.sh`.

## License

[MIT](LICENSE)
