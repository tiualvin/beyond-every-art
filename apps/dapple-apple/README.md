# Dapple for iPhone and iPad

An offline coloring study from Beyond Every Art. This first build follows one page, **Bakery Nap**, from the Library through coloring, history and a cold reopen. Dapple is a working name for internal testing.

## Run on a Mac

1. Unzip the entire folder and double-click **Dapple.xcodeproj** in Finder.
2. Choose **Dapple** and an installed **iPhone or iPad Simulator** running iOS 17 or later. The project targets Xcode 16.2 or newer.
3. Press **⌘R**. Tap **Start coloring** in the Library.

The source includes the project, scheme, artwork, native code and shader. No package install, server or Apple account is needed for the Simulator. Leave signing and the development team unset. This ZIP contains source code. It cannot install an app directly on an iPhone.

**Validation status.** The engine and project checks passed on Linux. Xcode compilation, Simulator launch and device feel still need a Mac. See [Verification](VERIFY.md) for the test record and optional Mac checks.

## Try it

- Draw across the awning. Use the separate **Undo** and **Redo** buttons, even with a tray open.
- Tap a tool to select it. Tap the selected Brush or Move again, or hold it, to open options. VoiceOver offers named options actions. A hold gives one light haptic when enabled.
- Switch among Pencil, Ink, Marker, Pastel and Wash. **Adjust** replaces the previews in the same tray. Each brush remembers its size and opacity. Pressure and **Stay inside the lines** apply across brushes. A stroke that starts on printed ink in this mode makes no mark.
- Tap the swatch for three palettes, recent colors and a mixer. **Close** or tap outside the tray to resume. The dismissal tap cannot paint.
- Move, pinch and turn with two fingers, or use Move and its controls. Lock freezes the current view. **Fit** returns the paper to its initial framing. Hide the controls with the diagonal arrows. The separate brush bubble or a two-finger tap brings them back at the same zoom.
- Return to the Library with the back arrow. Choose **Continue coloring** after reopening. Page settings include starter colors, haptics, system/light/dark appearance and the artwork credit. **About this page** also shows the active display path.

## How it works

SwiftUI owns the Library and controls. A UIKit view handles direct and coalesced finger and Pencil samples. The portable Swift and C engine computes variable-width stroke coverage and clips it to the first region. It keeps printed ink separate and blends a self-crossing wash once per stroke. The eraser reveals the warm paper beneath the starter colors.

MetalKit presents the changed paint tiles, the illustration and the printed contours with a single ordered command queue. Paper transforms stay outside SwiftUI. The app falls back to a software display when Metal is unavailable. The five samples use the same brush engine as the page.

The root project has no third-party runtime dependencies. `Package.swift` runs portable engine tests. The optional `Scripts/bake-regions.mjs` reproduces the source mask during artwork maintenance. Its output is included.

## Your drawing

- The app uses bundle ID `local.dapple.apple.pilot` and `Application Support/DappleApple-v1/bakery-nap` inside its own sandbox. It never imports or alters Expo saves. Removing the app or erasing its Simulator can remove its work.
- Each finished stroke goes to a serial writer. Immutable mark files, a checked history index, the starter switch and a redo cursor survive a close. The writer retains a previous generation. A failed drawing save keeps the editor open with Retry.
- If recovery is needed, the app previews the readable marks. **Keep recovered copy** first archives the original files under `DappleApple-v1/Recovery`. It blocks unknown versions and mismatched artwork. Brush preferences are separate.
- Recent undo uses a bounded tile cache. Older changes replay off the input thread. On a clean close with at least 64 visible marks, the app can store a purgeable image of the page before the last 16 strokes. A mismatched or missing cache triggers full replay.

The [artwork credit and source hashes](CREDITS.md) accompany this project. It has no accounts, network service, payments, ads or theme store. Distribution, naming clearance and any future legacy import are separate decisions.
