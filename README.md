# MacTool

A small macOS menu bar utility with no Dock icon:

- **Blocks Ctrl + Click** as a right click: turns it into a normal click or ignores it.
- **Blocks Cmd + Q and Cmd + W**: each can be turned on separately, and either works only when pressed twice within a second or is always blocked. Menu commands still work. Applies to all apps or only selected ones, including any running program that is not in `/Applications`. A rule can also be limited to a program started by a specific launcher, for example `java` only when a game launcher started it.
- **Pins the Dock to a chosen display**: pushing the cursor against the bottom of another display no longer pulls the Dock there. Works when the Dock is at the bottom of the screen.
- Can **launch at login**.

## Build

```sh
Scripts/build.sh
open build/MacTool.app
```

The script signs the app with the first valid Apple Development certificate so the permission survives rebuilds. Set `SIGN_IDENTITY` to use another one. Without a certificate the app is signed ad hoc and the permission must be granted again after every build.

Move the app to `/Applications` before turning on Launch at Login.

## Permission

Requires Accessibility access: System Settings → Privacy & Security → Accessibility.

## Tests

```sh
swift test
```
