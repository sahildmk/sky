# Sky

A better home for your screenshots on macOS.

Keep taking screenshots the way you already do, with ⇧⌘3, ⇧⌘4 or ⇧⌘5. Sky notices each one as soon as macOS saves it and shows your recent screenshots in a small stack at the top of your main display. Point at the stack and it fans out so you can grab, copy, preview or bin any of them.

Sky is a native macOS app written in Swift, SwiftUI and AppKit, and uses Liquid Glass. It lives in the menu bar, has no Dock icon and never takes focus away from the app you're working in.

## What it does

**The welcome tour**

- The first time Sky opens, a card on the desktop walks you through Sky using the real shelf: take a screenshot, point at the stack, preview a screenshot, bring the shelf back with the shortcut (and change it if you like), and see the name Sky gave your screenshot. It ends with two choices, Open at Login and skipping macOS's floating thumbnail. Each step moves on as soon as you do the thing it asks, or you can skip it.
- The card stays out of your screenshots, and it doesn't take keyboard focus from the app you're in until you click it. Take the tour again from the menu bar.

**The shelf**

- A new screenshot drops onto a stack at the top of your main display and goes straight onto the clipboard, ready to paste. The stack hides itself a few seconds later.
- A second or two later, Sky renames the new screenshot to a lowercase, hyphenated description of what it shows followed by when you took it, such as `add-expense-form-2026-11-15-21-11-41.png` in place of `Screenshot 2026-11-15 at 9.11.41 pm.png`. Its card keeps its place on the shelf, and if the screenshot is still on the clipboard, the clipboard follows the new name. If the name is taken, Sky adds `-2`, `-3` and so on.
- Bring the shelf back at any time the way you'd bring up an auto-hiding Dock: rest the pointer against the middle of the top edge of your main display for a moment. Passing through on the way to a menu, or dragging a window up there, doesn't count.
- Point at the stack to fan it out into a row of your most recent screenshots.
- Point at a screenshot to see how old it is and to copy it, show it in Finder, move it to the Trash or take it off the shelf. Press C or ⌘C to copy the screenshot under the pointer. While the pointer is over the shelf it has keyboard focus, without bringing Sky to the front; it hands focus back as soon as the pointer leaves.
- Drag a screenshot from the shelf straight into Slack, Mail, Finder or anywhere else that accepts files.
- Copying puts both the image and the file on the clipboard, so pasting works in chat apps and in Finder.
- The shelf lets clicks through everywhere except over the screenshots themselves.

**The keyboard**

- Press ⌃⇧3 from any app to bring the shelf down with your newest screenshot selected. Change the shortcut in the welcome tour or in Settings (⌘, from the menu bar icon). If the shortcut is still ⇧⌘6, which macOS now uses for Visual Intelligence, Sky moves it to ⌃⇧3 once.
- ← and → select a screenshot, Space previews it, Return copies it and closes the shelf so you can paste straight away, C or ⌘C copies it, ⌘⌫ moves it to the Trash, and Esc or the shortcut again closes the shelf. The keys are shown along the bottom of the shelf while you use it.
- Opened this way, the shelf keeps keyboard focus without bringing Sky to the front, and closes if you click into another app. Pointing at a card selects it too, so you can mix the two. When the shelf is up because you're pointing at it, only C and ⌘C reach it, so typing meant for another app can't trash or close anything.

**The preview**

- Click a screenshot to open it in a minimal preview window: a fixed 16:9 pane in the middle of the screen that every screenshot fits inside, so stepping between screenshots never resizes it. Small screenshots are shown at their real size rather than enlarged.
- ← and → step through your recent screenshots. ⌘C copies, ⌘⌫ moves to the Trash, ⌘O or a double-click opens the file in its usual app, and Esc or Space closes the preview.
- Clicking anywhere else closes it.

**The menu bar**

- Show or hide the shelf, clear it, or open your screenshots folder.
- _Copy New Screenshots_ turns the automatic copy on or off.
- _Name New Screenshots_ turns the renaming on or off. Describing what a screenshot shows needs Apple Intelligence; without it, or if the model can't describe one, the file is named `screenshot-` followed by the date and time.
- _Show Shelf at Top Edge_ turns the top-edge reveal on or off.
- _Keep Shelf Visible_ stops the shelf hiding itself.
- _Skip macOS Floating Thumbnail_ turns off the small preview macOS shows in the corner after a capture. macOS waits for that thumbnail to go away (about five seconds) before it saves the file, so turning it off puts screenshots on the shelf straight away. This changes the same setting as the Options menu in the Screenshot app.
- _Open at Login_.
- _Take the Tour_ runs the welcome tour again.

## How Sky finds your screenshots

Sky watches the folder macOS saves screenshots to: the location chosen in the Screenshot app's Options menu, or your Desktop if you never changed it. If you change the location, Sky follows it within a few seconds.

A file counts as a screenshot when macOS has tagged it as a screen capture (the `kMDItemIsScreenCapture` metadata macOS writes on every capture). Sky doesn't rely on the file name, so it works in any language and with any naming or file format setting, and it ignores other images in the same folder.

Sky reads your screenshots and never uploads them anywhere. Names are made on your Mac by the Apple Intelligence model, from the image and the text Vision reads in it.

## Requirements

- macOS 27 Golden Gate or later
- Xcode 27 or later (Swift 6.4 or later) to build
- Apple Intelligence, for naming new screenshots after what they show

## Build and run

```sh
git clone https://github.com/sahildmk/sky.git
cd sky
cd apps/macos
scripts/build-app.sh      # builds build/Sky.app
open build/Sky.app
```

The first time Sky looks at your screenshots folder, macOS asks whether Sky may access it (for example "Sky would like to access files in your Desktop folder"). Allow it, or Sky can't see your screenshots.

The build is universal (Apple silicon and Intel) and signed ad hoc, which is enough to run it on the Mac that built it. To sign with your own Developer ID certificate, which adds a secure timestamp and is what notarisation needs:

```sh
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" scripts/build-app.sh
```

To keep Sky around, drag `build/Sky.app` into `/Applications` and turn on _Open at Login_ from its menu.

## Development

```sh
swift build                 # build everything
swift test                  # run the unit tests
swift run SkySnapshots out  # render the shelf and preview to PNGs in ./out
```

`SkySnapshots` draws the shelf (collapsed, expanded and hovered) and the preview window to image files, using the newest screenshots in your screenshots folder. Pass a folder first to use other screenshots: `swift run SkySnapshots path/to/screenshots out`.

Liquid Glass only draws in a live window, so each view is shown in a window placed behind the desktop wallpaper and captured from there with ScreenCaptureKit. Nothing appears in front of you, so you can check a visual change while you keep working. The app running it (your terminal, for example) needs the Screen Recording permission.

### Layout

| Target         | What it holds                                                                                                                                                                                              |
| -------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `SkyCore`      | Logic with no UI: recognising screenshot files, resolving the screenshots folder, and the geometry of the shelf and the preview. Covered by `Tests/SkyCoreTests`.                                          |
| `SkyApp`       | The menu bar item, the folder watcher, the shelf, preview and settings windows and their SwiftUI views. Global shortcuts come from [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts). |
| `Sky`          | The app's entry point.                                                                                                                                                                                     |
| `SkySnapshots` | The off-screen renderer described above.                                                                                                                                                                   |

## Licence

MIT. See [LICENSE](../../LICENSE).
