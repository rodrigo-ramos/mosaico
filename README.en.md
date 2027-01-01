# Mosaico

[Español](README.md) · **English**

A free macOS app for arranging windows in more splits than the system offers: thirds, sixths,
⅔ + ⅓ and layouts you create yourself. It also works with an iPad as a second display.

It appears when you rest the cursor on a window's green button, with a shortcut or from the menu
bar. It works offline and sends no data.

## Requirements

- macOS 13 or later. Tested on macOS 26.
- Apple's free command line tools: `xcode-select --install`.
- You don't need the full Xcode or a developer account.

## Build and install

```bash
git clone https://github.com/rodrigo-ramos/mosaico.git
cd mosaico
bash instalar.sh
```

The script builds the app with `swiftc`, copies it to Applications and opens it. If Apple's tools
are missing, it opens their installer and waits for it to finish. The script's messages are in
Spanish.

Then turn on **Mosaico** in System Settings > Privacy & Security > Accessibility. macOS requires
this permission to move other apps' windows.

### Update

```bash
git pull
bash instalar.sh
```

Each build changes the local signature, so you have to turn the Accessibility permission on
again. If Mosaico already appears turned on and doesn't respond, turn it off and on.

### Uninstall

Quit Mosaico from its menu and move `Mosaico.app` to the Trash. Settings are in
`~/Library/Application Support/Mosaico`.

## User guide

### 1. Open the panel

There are three ways to open it:

- **Green button:** rest the cursor on the green button of any window. The panel appears over the
  macOS menu and closes by itself when you move the cursor away.
- **Shortcut:** press ⌃⌥M (Control + Option + M). You can change it in the options menu.
- **Menu bar:** click the Mosaico icon.

<img src="docs/capturas/en/green-button.png" width="306" alt="Mosaico panel open over the green button of a Finder window">

To close it, press Esc or click outside it.

### 2. Move a window

With **Move** selected, each thumbnail is a layout and each rectangle inside it is a zone. Click
the zone where you want the active window. When you hover over a zone, Mosaico shows on screen
where the window will go. The bottom line says which window will be moved.

<img src="docs/capturas/en/panel-move.png" width="306" alt="Panel in Move mode with twelve layouts">

For example, the third thumbnail in the first row splits the screen into thirds: click its left
zone to put the window in the left third.

### 3. Arrange several windows at once

With **Arrange** selected, click a whole thumbnail. The active window goes to the first zone and
the next visible windows on that display fill the others, in order.

<img src="docs/capturas/en/panel-arrange.png" width="306" alt="Panel in Arrange mode">

### 4. Choose a display or send to the iPad

If you have more than one display, the panel shows a row with their names. Pick one before
clicking the zone. With the iPad as a second display (Sidecar), it appears as "iPad".

### 5. Options

The panel's gear button, or a right-click on the menu bar icon, opens the options:

<img src="docs/capturas/en/options-menu.png" width="512" alt="Mosaico options menu next to the panel">

| Option | What it does |
| --- | --- |
| Create or Edit Layouts… | Opens the editor |
| Space Between Windows | No space, small, medium or large |
| Shortcut to Open the Panel | ⌃⌥M, ⌃⌥V, ⌃⌥⌘M or ⌃⌥Space |
| Show on the Green Button | Turns the panel on the green button on or off |
| Open at Login | Opens Mosaico when you log in |

### 6. Create your own layouts

In the editor:

1. In **Edit**, keep "New Layout" or pick a built-in one to start from a copy.
2. Click a zone to select it (it turns blue).
3. Split it with **2 Columns**, **3 Columns**, **2 Rows** or **3 Rows**. **Remove Zone** merges it
   with its neighbor and **Equalize** makes all zones the same size.
4. Drag the lines between zones to resize them. They snap to common fractions, such as ⅓ or ½.
   Each zone shows its width and height as percentages.
5. Type a name and click **Save**.

<img src="docs/capturas/en/editor.png" width="660" alt="Layout editor with a two-thirds zone and two stacked zones">

Your layouts appear at the top of the panel, under "My Layouts". To delete one, pick it in
**Edit** and click **Delete**.

### Languages

Mosaico uses the primary macOS language if it's one of these: Spanish, English, French, German,
Portuguese, Italian, Japanese, Korean or Simplified Chinese. With any other primary language it
appears in English.

To try another language without changing your Mac's:

```bash
open -a Mosaico --args -AppleLanguages "(fr)"
```

## Known limitations

- macOS doesn't allow adding options to its green button menu: Mosaico appears over it and covers
  it. Clicking the button still enters full screen.
- Some apps have a minimum size larger than the chosen zone. The window may cover part of the
  neighboring zone.
- The shortcut is chosen from a list; you can't record a custom one.

## Technology

| Part | Technology |
| --- | --- |
| Language | Swift 5 |
| Interface | AppKit |
| Moving windows | macOS Accessibility API |
| Global shortcut | Carbon (`RegisterEventHotKey`) |
| Launch at login | ServiceManagement |
| Settings | Local JSON |
| Languages | `Localizable.strings` per language; English if the system's isn't available |
| Build | `swiftc`, no Xcode project or external dependencies |

- `Core/`: layouts, geometry and saving. Doesn't depend on AppKit.
- `App/`: panel, editor, shortcut and window moving.
- `Tests/`: checks for `Core/`.
- `Recursos/`: icon, `Info.plist` and translations (`<language>.lproj/Localizable.strings`).
- `docs/capturas/`: guide screenshots (`en/` for this English guide).

The code, comments and file names are in Spanish.

To run the tests:

```bash
swiftc -swift-version 5 Core/*.swift Tests/main.swift -o /tmp/pruebas && /tmp/pruebas
```

## License

[GPLv3](LICENSE). You can use, study, modify and share Mosaico. If you distribute a modified
version, share its code under the same license too.
