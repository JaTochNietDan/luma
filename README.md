<div align="center">

<img src="assets/icon.png" width="112" alt="Luma's purple sparkle icon">

# Luma

### Every menu. One shortcut.

Find the command you know is in there somewhere.

**Free forever · Made for Mac · Search stays on your device**

[Get Luma](https://github.com/JaTochNietDan/luma/releases) · [Report a problem](https://github.com/JaTochNietDan/luma/issues)

<img src="assets/preview.png" width="680" alt="Luma's native command palette, showing app menu commands, favorites, and keyboard shortcuts">

<sub>Preview with example commands. Your palette shows the app you’re using.</sub>

</div>

## Less hunting. More doing.

You know the action. You just can’t remember which menu it lives in.

Press **Control + Option + Space**, type what you’re looking for, and press **Return**. Luma brings the current app’s menu commands into one searchable palette, with their keyboard shortcuts right beside them.

- **Results as you type.** Text and fuzzy matches appear first; smart suggestions arrive in the background. Even a large browser menu won’t put typing behind vector indexing.
- **Describe what you mean.** Smart search uses local sentence embeddings to find related commands. Exact matches still come first.
- **Keep the good ones close.** Star your favorites. Recently used commands get a little boost.
- **Stay on the keyboard.** Arrow keys move, Return runs, and Escape gets you back to work.
- **Pick your app.** Use the app name above the results to search another running app without switching windows.
- **Feel at home.** A native Mac interface, light and dark appearance, and a small home in your menu bar.
- **Keep up effortlessly.** Sparkle checks for updates and verifies signed downloads.

## Get started

1. Download Luma from [Releases](https://github.com/JaTochNietDan/luma/releases) and move it to **Applications**.
2. Open Luma and follow its **Enable Accessibility** button. Turn on Luma in System Settings.
3. Switch to your favorite app and press **⌃⌥Space**.

Prefer **⇧⌘P**? Choose it from Luma’s menu-bar menu. You can also enable **Launch at Login** there.

**Requires macOS 13 or later.** The initial download is for Apple silicon Macs. This is an early preview; please tell us where it gets in your way.

## Your commands stay yours

Luma reads the menu of the app you’re using when you open the palette. Search runs locally. There’s no account, API key, subscription, or analytics service. Favorites, recent-command identifiers, and a cache of computed search vectors are stored on your Mac. The vector cache uses hashed keys rather than storing menu labels or search queries.

Update checks contact GitHub to find new releases. Your searches and app menus aren’t sent with them.

## A few things to know

Some apps don’t expose all their menus to macOS Accessibility. Commands that are unavailable in the app remain unavailable in Luma. Recent menu snapshots are reused for up to 30 seconds. If an app’s menus change, use **Refresh**. The palette shows the best 200 results; keep typing to narrow them down.

Smart search currently uses Apple’s English sentence model when available. Other languages still work with text matching; if the model isn’t installed, fuzzy search continues to work. A suggested match is just a suggestion: Luma only runs the command you select.

Luma is an independent, open-source alternative inspired by menu command palettes such as Paletro. It isn’t affiliated with Paletro or AppMakes.

## Made to stay out of your way

Luma has a Rust search core and a native AppKit/SwiftUI interface. It has no browser runtime, continuous menu polling, or rendering loop. Text search has its own fast queue. Menu scans stream useful commands before deep history entries; missing vectors warm in small background batches and are reused across launches. Closing the palette cancels remaining background work.

Curious about building it or contributing? See the [developer guide](docs/DEVELOPMENT.md).

---

Free to use, change, and share under the [MIT license](LICENSE). [Third-party notices](THIRD_PARTY_NOTICES.txt).
