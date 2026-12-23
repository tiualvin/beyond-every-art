# Gleam for iPhone and iPad

Gleam is an offline coloring book from Beyond Every Art. This native project includes all twelve drawings from [the React Native app at #270](https://github.com/tiualvin/beyond-every-art/tree/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple), the free daily selection, and two optional test unlocks. Gleam is the new display name for internal testing. The Xcode project and scheme keep the name Dapple. The app uses the same bundle identifier, saved drawings and preferences.

## Open in Xcode

1. Extract the entire ZIP into a new folder and open **Dapple.xcodeproj**.
2. Select the **Dapple** scheme and an installed **iPhone 16e** or **iPad** Simulator running iOS or iPadOS 17 or later.
3. Press **⌘R**. In the Library, scroll past **Today & themes** to the grid and tap **Bakery Nap**. Draw, undo, redo and return with the back arrow. Quit and reopen to check **Continue**.
4. Tap **Fill**. Only the floating brush should remain. Draw through the old toolbar position, tap the brush to restore controls, then tap **Fit**.

Use Xcode 16.2 or later. Native Liquid Glass needs Xcode 26 or later and iOS or iPadOS 26 or later. Earlier combinations use a frosted material. Reduce Transparency or Increase Contrast selects solid surfaces. If the Metal compiler is missing, check Xcode → Settings → Components → Metal Toolchain.

The Simulator needs no development team, Apple account, package installation or server. Leave the development team unset. This is source code for Xcode. The ZIP cannot install an app directly on a phone.

## Test the unlocks

Run the default **Debug** scheme. Both offers use the earlier simulated rewarded-ad flow. They work offline.

| What you want | Where to find it                                  | After completing the test                               |
| ------------- | ------------------------------------------------- | ------------------------------------------------------- |
| Moonrise Cove | Library → **Bonus page** beneath Today and Themes | Open Moonrise Cove and color it like any other drawing. |
| Dawn and Dusk | Top-right gear → Appearance → a locked theme      | Choose either theme. Both remain available in Settings. |

Choose **Start test ad** and then **Complete test ad**. One completion earns only the selected reward. **Skip**, **Simulate error**, dismissal, leaving the foreground and a failed receipt write keep it locked. You can retry. Relaunch with the same book to verify access persists. There are no live ads, purchases, tracking, accounts or payment SDKs.

A Debug launch argument of `-DappleDisableTestAds` hides new offers. Release also hides them. Both can reopen test content previously earned in that book, so existing work remains reachable. Test receipts are local fixtures. Any commercial entitlement system would need separate verification.

## Browse and customize

- **Library**, **Favorites** and **Studio** share a floating SwiftUI dock on iPhone and iPad. Tap a tab or slide across the pill and release. Only the indicator moves. Reselecting a tab keeps your position. Search sits beside the tabs, and the gallery scrolls above both controls.
- **Continue** opens your latest unfinished drawing. A page with only saved Redo history qualifies. The card is absent on a fresh book and excludes finished pages and saves waiting for review.
- On taller phones, **Continue**, **Today** and **Themes** use the space above the bonus page for larger previews. Short windows and larger text sizes let the content scroll.
- **Today** features one free drawing from the six-page rotation at local midnight. When it is also your most recent drawing, **Continue** shows **Today · Free** and opens the same document.
- **Themes** jumps straight to Cozy, Animals or Places. In the filter row, tap **Levels** to browse Easy, Medium and Hard, then **Themes** to switch back. Each mode remembers your last choice while you stay in the same section. At standard text sizes the Library uses two columns. A narrow window with large type can use one.
- The separate **Search** button starts with the current section and filters. Search by title, artist credit, subject or collection. Opening a drawing preserves the search. Closing Search takes you back to the original list. The supplied catalog credits Beyond Every Art and has no individual artist names.
- **Page options** are available by holding a drawing or tapping its three dots. Add or remove a favorite, mark a page finished, change the starter colors or view the credit. After closing a page, **About this page** shows whether the last session used Metal or the software fallback.
- **Favorites** supports search, filtering and sorting by pin date or title. **Studio** groups saved work by progress or collection. Editing a finished page returns it to In progress.
- The **Settings** gear stays at the upper right as you scroll in Library, Favorites, Studio and Search. Use it to choose System, Light, Dark or Pastel for free. You can also choose Paper or Fixed as the opening mode, toggle gesture tips and haptics, and select a starting palette. Appearances change the interface and drawing desk. Printed lines and pigments retain their colors.
- A fresh book includes four starter examples and four favorites. **In progress** starts with your first edit and keeps pages with saved Redo history. Untouched examples remain available in Library and under **Unstarted** when favorited. **Hide starter colors** keeps your strokes and eraser marks. Moonlit Story has an example cover and opens as line art.

## Color and move the paper

- On iPad, the top and bottom controls share a centerline in portrait and landscape. Undo and Redo keep their own place beside the four tools. When the fitted page leaves room on the right, the brush list opens there. Otherwise the previews sit in a row above the tools. Compact windows use the phone layout.
- Tap Brush or Move to select it. Tap it again, hold it or use the named VoiceOver action for options. A hold gives one light haptic when enabled. The five stroke previews stay open when switching brushes. Tap the swatch below to choose a color and the brush icon to return. Adjust remembers size and opacity for each brush.
- Pressure and **Stay inside the lines** apply across brushes. Start inside a shape, draw across its edge and lift before starting another. A contact on a printed line is ignored with clipping enabled. The eraser preserves printed contours.
- Open the color swatch for palettes, **Recent** and **Mix color**. Drag around the wheel to change hue and toward the center to reduce saturation. Adjust brightness beside the wheel. With larger text, the mixer offers three labeled sliders. VoiceOver can also adjust saturation on the wheel.
- A wheel drag previews the color live and saves the final choice on release. Starting a stroke, leaving the picker or backgrounding the app also commits the shade. With haptics on, a new brush or swatch gives selection feedback. Dragging the wheel stays quiet.
- Tap exposed paper to dismiss a tray without painting. Drag with Brushes, Adjust or Colors open to draw from your first touch. Undo and Redo stay in their own bubble while using tools.
- Every drawing opens straight in Paper and Fixed modes. In Paper mode, pan, pinch and turn with two fingers. Select Move to drag with one. A remaining finger can pan after a pinch. Fixed locks the current position. **Fit** straightens and centers the page with room for the open tray so switching tools keeps the sheet still.
- **Fill** straightens and enlarges the page to cover the window, crops the edges and hides all tools, including Undo and Redo. The diagonal arrows hide controls at the current zoom. Tap the floating brush or tap once with two fingers to reveal the tools. Fit restores the whole page. These actions preserve the drawing and its history.
- Ink can extend under the controls. A stroke can start just above the toolbar. The editor asks iOS to hide system overlays. The system retains control of protected gestures and iPad multitasking.

## Local storage

The bundle ID is `local.dapple.apple.pilot`. Page folders live under `Application Support/DappleApple-v1/<page-id>`. Existing native Bakery Nap saves and preferences remain readable. Opening a version-one native drawing leaves it unchanged. The next edit writes the new checked index with completion status. The app never reads or changes Expo saves. Removing the app or erasing its Simulator can remove your work.

The serial writer saves immutable mark files, a checked index, starter state, history cursor and a previous generation. If saving fails, the editor stays open. Retry or use **Save a copy to Files** for a separate native folder. There is no import screen. A recovery preview lets you leave the original files alone or choose **Keep recovered copy** to archive them under `DappleApple-v1/Recovery` before continuing.

A bounded undo cache keeps recent edits fast. Long documents can use a verified, disposable replay cache. Missing or stale cached pixels trigger full replay. Local preferences and test receipts are independent of page histories.

## Implementation and checks

SwiftUI owns the gallery and controls. UIKit collects coalesced finger and Pencil samples. Swift and C compute stroke coverage and region clipping. MetalKit uploads changed paint tiles and composites the sheet, user pigment and immutable print. A software path uses the same paint data. Previews render away from the stroke path.

See [credits and provenance](CREDITS.md), the [earlier ten-reviewer report](REVIEW.md) and [verification record](VERIFY.md). Linux checks cover the engine, resources and project structure. Run **⌘U** in Xcode for the hosted and UI suites, or use `bash Scripts/check-mac.sh` to test both Simulator sizes. Apple compilation, visual behavior and real device performance still need verification.
