# Gleam for iPhone and iPad

Gleam is an offline coloring book from Beyond Every Art. This native project includes all twelve drawings from [the React Native app at #270](https://github.com/tiualvin/beyond-every-art/tree/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple), plus two rotating reward drawings and two Premium drawings. The twelve original pages remain free. Gleam is the new display name for internal testing. The Xcode project and scheme keep the name Dapple. The app uses the same bundle identifier, saved drawings and preferences.

## Open in Xcode

1. Extract the entire ZIP into a new folder and open **Dapple.xcodeproj**.
2. Select the **Dapple** scheme and an installed **iPhone 16e** or **iPad** Simulator running iOS or iPadOS 17 or later.
3. Press **⌘R**. Tap the magnifying glass beside the dock, choose **Animals** and tap **Bakery Nap**. The print should expand from its tile and settle upright before the tools appear.
4. Draw, undo and redo. Tap **Fill**. Only the floating brush should remain. Draw through the old toolbar position, tap the brush to restore controls, then tap **Fit**.
5. Go back to Search. **Animals** should still be selected. Tap the **X** beside the search field to return to Home. Quit and reopen to check **Continue**.

Use Xcode 16.2 or later. Native Liquid Glass needs Xcode 26 or later and iOS or iPadOS 26 or later. Earlier combinations use a frosted material. Reduce Transparency or Increase Contrast selects solid surfaces. If the Metal compiler is missing, check Xcode → Settings → Components → Metal Toolchain.

The Simulator needs no development team, Apple account, package installation or server. Leave the development team unset. This is source code for Xcode. The ZIP cannot install an app directly on a phone.

## Test the unlocks

Run the default **Debug** scheme. The daily drawing and the theme pack use the simulated rewarded-ad flow. They work offline.

| What you want                   | Where to find it                                  | After completing the test                                                |
| ------------------------------- | ------------------------------------------------- | ------------------------------------------------------------------------ |
| Moonrise Cove or Daybreak Peaks | Home → **Today & Themes** → lock and play badge   | Open the drawing. It stays available in Search when the next day begins. |
| Dawn and Dusk                   | Top-right gear → Appearance → a locked theme      | Choose either theme. Both remain available in Settings.                  |

Choose **Start test ad** and then **Complete test ad**. One completion earns only the selected reward. **Skip**, **Simulate error**, dismissal, leaving the foreground and a failed receipt write keep it locked. You can retry. Relaunch with the same book to verify access persists. There are no live ads, purchases, tracking, accounts or payment SDKs.

A Debug launch argument of `-DappleDisableTestAds` hides new offers. Release also hides them. Both can reopen test content previously earned in that book, so existing work remains reachable. Test receipts are local fixtures. Any commercial entitlement system would need separate verification.

## Home, Library and Studio

Home, Library, Studio and Search keep their title and Settings above the scrolling artwork. The dock has three monochrome tabs and a separate Search button. Tap or slide between tabs. Artwork scrolls underneath the glass, and the last item can scroll clear of it. All three symbols and captions share the same alignment on iPhone and iPad. Large accessibility sizes and short landscape windows use symbols with spoken labels. Opening a book, Journal, Settings or the editor hides the dock.

- **Home** opens with **Continue** when you have unfinished work. Swipe **Today & Themes** horizontally. A lock and play badge marks the daily unlock, an open lock an earned drawing, a star a featured page, a sun the free daily page and a crown a Premium page. Use Search for subject filters. The carousel skips the drawing shown in Continue. A redo-only save qualifies for Continue. A finished page, starter example or save awaiting recovery does not.
- **Today’s unlock** alternates between Moonrise Cove and Daybreak Peaks at local midnight. Each simulated ad earns only its own drawing. A completed unlock stays earned on later rotations. The free journal suggestion rotates separately and never requires an ad.
- **Gleam Premium** sits below the carousel. In Debug, tap **Start free trial** to enable the session preview. Tapping **Star Garden** or **Above the Clouds** first shows the drawing and offer. Closing it leaves the page locked. Starting the trial there opens the selected drawing.
- **Slow mornings** opens Cozy search results. **Today’s Color Journal** opens the journal, where **Tap to color** uses the linked drawing or today’s free suggestion. **Mix your own colors** opens My palettes.
- **Search** opens a drawing grid from any tab. Tap the magnifier to expand the dock into a field and a separate **X**. The field rises with the keyboard while the results scroll. Search by title, collection, artist or subject. Tap the magnifier again to show or hide the keyboard. The small clear button removes the query. The separate **X** closes Search. Each drawing shows its collection. An open lock means free, a seal means earned, a crown means Premium access and a closed lock opens a Premium preview. VoiceOver reads the access state.
- **Themes** and **Levels** narrow the results. For example, type **flower** in **Animals** to find scenes with daisies, lilies or tulips. Choose **Show all** to keep the query and see Flower Shop and Garden anemones first. Returning from a drawing keeps the query, filters and scroll position. Closing Search takes you to the original tab and scroll position.
- **Library → Saved** keeps your existing favorites, including their order. Hold a page or tap its three dots to save or remove it. The sort menu includes an inline text filter. **Library → Projects** includes all personal work, even pages you haven’t saved to your collection. Browse **In progress**, **Finished** or **Collections**. Mark a page finished through its menu. Drawing on it again returns it to In progress.
- **Studio** opens with Today’s mood and thoughts, a coloring shortcut and **Add Entry**. **My Bookshelf** shows four portrait covers. Highlighted books appear first and available coloring collections fill any remaining spaces. Tap a cover to read, or tap the heading to manage books and browse every collection.

## Color Journal

Open **Add Entry** in Studio or the Color Journal. Tap a mood or a color, then **Save entry**. A suggestion never attaches itself. Tap a print or **Choose artwork** to link a page, then **Tap to color** to keep a private draft and draw. Use **Add a reflection** to write in your own words. Save there or go back to the same draft. Cancel lets you keep or discard the draft. A color-only entry opens as a color study. Tap **Edit** to add a drawing later, or use the trash button and confirm to delete just the entry and its draft. Drawings are saved independently. **Tap to color** on Today still opens the editor directly.

- **Entries** lists drafts and history. Open an entry to edit or delete it. Deleting it leaves your drawing intact.
- **Calendar** lets you select a day and add an entry there. Multiple entries per day are supported.
- **Look back** groups entries and artwork by month and year. Work is dated after a verified editing session or an explicit finish. Gleam leaves older sessions undated. Linked artwork shows its current colors. A year print contains the visible artwork and color ribbon without any written reflections.

The journal is local to this installation. Its directory is excluded from device backup and uses complete file protection on iOS. The app masks journal views while inactive. There is no ad or analytics path for entries. If you delete the app, journal content can be lost.

## My Bookshelf

On a landscape iPad, the live book stays on the left while the cover options scroll independently on the right. Tap the larger print under the controls to open Art. A suggested page only becomes the cover when you select it. Narrow windows and accessibility text sizes put the tools below the book.

1. Choose **Create a book** or **+**, name it and select pages. Use **Arrange** to move or remove pages. Each page links to its original document and undo history.
2. Design a cover, preview the book, optionally turn on **Highlight in Studio**, then save. Use the star to change your highlights. With four highlighted, choose which one to replace. Hold a book to change its position. Tap the title or pencil to edit the book.
3. Tap a book or collection cover. Drag from the page edge or use the arrows. iPhone turns one page at a time. iPad turns a two-page spread in either orientation, including Split View. Reduce Motion switches pages immediately. **Color** opens the drawing or lets you choose between two drawings. A blank facing page at the end stays out of the editor and the PDF.
4. Open **Finished artwork** to view completed work. Choose **Design an exhibition** to try different arrangements, frames and backgrounds. Removing a book or exhibition leaves its drawings alone.

## Palettes and Premium testing

- **Settings → My palettes** creates named palettes of up to seven swatches. Mix, reorder or remove colors. The editor’s palette menu includes them alongside the built-in choices. Existing starting palettes, recent colors and the mixer stay available.
- Free access includes two books with standard covers, three personal palettes, all basic journal actions and history, and the finished-art viewer. These are test limits.
- In Debug, **Settings → Try Premium** or an interactive preview enables Premium for this process. Try unlimited books and palettes, cover materials, artwork and type, spine finishes, journal appearances and prompts, harmonies, sampling a finished drawing, exhibitions and export. Disable it or relaunch to test expiry. Books, styles, exhibitions, journal history, palettes, free art and earned drawings stay accessible. Work on the two Premium drawings stays on disk and becomes available again when you reactivate Premium.
- Release has no test switch or store connection. There are no live subscriptions. Offline rewarded ads are independent of Premium.
- To export a presentation, use the share button in the full-screen viewer. The PDF uses the app’s preview images and includes artwork credits. It is intended for screen viewing. A year print is a separate PNG saved to Files on request.

## Color and move the paper

- On iPad, the top and bottom controls share a centerline in portrait and landscape. Undo and Redo keep their own place beside the four tools. When the fitted page leaves room on the right, the brush list opens there. Otherwise the previews sit in a row above the tools. Compact windows use the phone layout.
- Tap Brush or Move to select it. Tap it again, hold it or use the named VoiceOver action for options. A hold gives one light haptic when enabled. The five stroke previews stay open when switching brushes. Tap the swatch below to choose a color and the brush icon to return. Adjust remembers size and opacity for each brush.
- Pressure and **Stay inside the lines** apply across brushes. Start inside a shape, draw across its edge and lift before starting another. A contact on a printed line is ignored with clipping enabled. The eraser preserves printed contours.
- Open the color swatch for palettes, **Recent** and **Mix color**. Drag around the wheel to change hue and toward the center to reduce saturation. Adjust brightness beside the wheel. With larger text, the mixer offers three labeled sliders. VoiceOver can also adjust saturation on the wheel.
- A wheel drag previews the color live and saves the final choice on release. Starting a stroke, leaving the picker or backgrounding the app also commits the shade. With haptics on, a new brush or swatch gives selection feedback. Dragging the wheel stays quiet.
- Tap or pull down the tray’s chevron to collapse it. Tap exposed paper to dismiss a tray without painting. Drag with Brushes, Adjust or Colors open to draw from your first touch. Undo and Redo stay in their own bubble while using tools.
- A visible print expands to the editor’s Fit position as the document loads. If the source is no longer visible, the page opens near its final size. Reduce Motion and VoiceOver skip the zoom. Recovery takes priority over the transition.
- Every drawing opens straight in Paper and Fixed modes. In Paper mode, pan, pinch and turn with two fingers. Select Move to drag with one. A remaining finger can pan after a pinch. Fixed locks the current position. **Fit** straightens and centers the page with room for the open tray so switching tools keeps the sheet still.
- **Fill** straightens and enlarges the page to cover the window, crops the edges and hides all tools, including Undo and Redo. The diagonal arrows hide controls at the current zoom. Tap the floating brush or tap once with two fingers to reveal the tools. Fit restores the whole page. These actions preserve the drawing and its history.
- Ink can extend under the controls. A stroke can start just above the toolbar. The editor asks iOS to hide system overlays. The system retains control of protected gestures and iPad multitasking.

## Local storage

The bundle ID is `local.dapple.apple.pilot`. Page folders live under `Application Support/DappleApple-v1/<page-id>`. Existing native Bakery Nap saves and preferences remain readable. Opening a version-one native drawing leaves it unchanged. The next edit writes the new checked index with completion status. The app never reads or changes Expo saves. Removing the app or erasing its Simulator can remove your work.

Studio adds separate versioned files under `CreativeShelf/data.json` and `PrivateJournal/data.json` inside this root. They reference bundled page IDs. Opening the update does not migrate or rewrite drawings, pins, tool preferences or reward receipts. Unreadable or newer files stay untouched.

The serial writer saves immutable mark files, a checked index, starter state, history cursor and a previous generation. If saving fails, the editor stays open. Retry or use **Save a copy to Files** for a separate native folder. There is no import screen. A recovery preview lets you leave the original files alone or choose **Keep recovered copy** to archive them under `DappleApple-v1/Recovery` before continuing.

A bounded undo cache keeps recent edits fast. Long documents can use a verified, disposable replay cache. Missing or stale cached pixels trigger full replay. Local preferences and test receipts are independent of page histories.

## Implementation and checks

SwiftUI lays out the gallery, floating dock, controls and opening print. UIKit collects coalesced finger and Pencil samples. Swift and C compute stroke coverage and region clipping. MetalKit uploads changed paint tiles and composites the sheet, user pigment and immutable print. A software path uses the same paint data. Previews render away from the stroke path.

See [credits and provenance](CREDITS.md), the [earlier ten-reviewer report](REVIEW.md) and [verification record](VERIFY.md). Linux checks cover the engine, resources and project structure. Run **⌘U** in Xcode for the hosted and UI suites, or use `bash Scripts/check-mac.sh` to test both Simulator sizes. Apple compilation, visual behavior and real device performance still need verification.
