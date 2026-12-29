# Verification record

The native project began on 16–17 December 2026 using a Linux cloud computer. The source baseline was [merged PR #270](https://github.com/tiualvin/beyond-every-art/pull/270) at `c649472ebe9d15ceacfa9dddd2831807242cb22e`.

**Mac validation is outstanding.** This computer has no Xcode, iOS SDK, Apple Metal compiler, Simulator, Instruments, iPhone, iPad or Apple Pencil. The Apple framework calls and shader still need an Xcode build. No on-device frame rate, touch latency, haptic feel, VoiceOver behavior or visual smoothness has been measured.

## Compact Home, pinned glass and Search motion · 29 December 2026

This revision starts at the merged reader build, `f332e49`. The Home offer keeps its column width. Its target height at the standard text size is about 182 points on the 414-point phone, compared with 260 in the supplied capture. The height grows to fit larger type. The close button on the right of the field returns to the original tab. The small clear button inside the field only clears the text.

Swift 6.2 on Linux passed 137 portable tests in Debug, Release and Address Sanitizer with leak detection disabled. The dock calculation covers 2,772 combinations of window and text size through the three phases. A separate smoke test exercised 48 Search route sequences with an array standing in for the navigation path. Project inventory, Swift syntax and format, strict core concurrency, all 55 artwork hashes and 3,200 brush comparisons passed.

### Checks on Apple platforms

Use **bash Scripts/check-mac.sh** on a Mac with an iPhone and iPad Simulator. Check iOS 26 Liquid Glass and the older material fallback separately. The following measurements and visual checks require an Apple runtime.

1. Check **Today & Themes** on a fresh and returning Home. Confirm one title per drawing and badges for the simulated unlock, free daily page, featured picks and Premium. Earn the unlock and verify the open lock. VoiceOver should describe each action. Check the full Premium card and its trial terms at standard and accessibility text sizes.
2. Tap and slide between Home, Library and Studio. Look for full captions with common baselines. Scroll each tab and Search. Verify that artwork passes behind the fixed title and gear without a solid edge. Repeat in landscape, Split View, light and dark appearance, and with Reduce Transparency enabled.
3. Start Search while partway through Home. Check the tab pill collapsing to the current icon, the field widening, then the detached X moving with the keyboard. Try a second opening, a quick cancellation, Settings, a hardware keyboard, VoiceOver and Reduce Motion. Opening **Slow mornings** should show Cozy without forcing the keyboard up.
4. Search **flower** in Animals. Tap the magnifier to hide and restore the keyboard, clear just the query, scroll the last result above the field, then close Search with the X. Check that the original tab and scroll position return.

Older sections below describe the builds named in their headings.

## Glass dock, Search and book reader · 28 December 2026

This revision starts at the merged Home build, ddb4c69. Swift 6.2 on Linux passed 136 portable tests in Debug, Release and Address Sanitizer with leak detection disabled. The project and Swift syntax checks, strict core concurrency, 55 asset hashes and 3,200 scalar and vector brush comparisons passed. CanvasKit 0.41.0 reproduced the artwork and generated catalog from the updated metadata.

An independent check covered 2,880 metadata lookups, 2,432 filter changes and 32 Studio cover slots across eight combinations of earned and Premium access. A disposable Linux harness exercised the reader coordinator with stand-ins for UIKit, including 704 forward and backward turns, canceled gestures, repeated updates, prepared images and odd final pages. These checks exercise the logic only.

### Checks for an iPhone and iPad Simulator

Run **bash Scripts/check-mac.sh** on a Mac. The hosted tests check the system tab symbols and page controller. The UI tests retain screen captures in the test reports.

1. In dark appearance, scroll a colorful Home card under the dock. Look for continuous artwork above and behind the bar, aligned symbols and full labels. The UI test samples the material beneath Library as the artwork moves. Also check Reduce Transparency and Increase Contrast, which can make the dock opaque.
2. In Search, choose **Animals** and type **flower** with a software keyboard. Confirm that the field follows the keyboard and the results scroll above it. Check Bakery Nap, Pond Pals and Moonlit Story, then broaden to **All** without retyping. Check the first two results, Flower Shop and Garden anemones. Test a locked drawing, the collection names and VoiceOver access announcements.
3. Compare Studio to Home. The title and gear should be 4.5 points higher and below the status bar. Check all four illustrated covers with no shelf, then star a personal book, close the app and reopen it. Test both the cover and the edit link.
4. Open **In Bloom** in a fresh book. Drag a page edge, reverse the turn, try the arrows and rotate. Expect one page on iPhone and a two-page spread on iPad, including a blank right face at the end. Test **Color** on both sides of the spread, return to My Bookshelf, and repeat with Reduce Motion. Check the exported page count, finished artwork and exhibitions separately.

## Home carousel and Premium preview · 27 December 2026

Swift 6.2 on Linux passed 131 portable tests in Debug, Release and Address Sanitizer with leak detection disabled. The scalar and vector brush checks matched across 3,200 strokes. The Xcode project inventory, Swift syntax, strict core concurrency and 55 asset hashes passed. CanvasKit 0.41.0 reproduced all 16 guides, 10 transparent prints and the Swift catalog. All 150 regions in the three new drawings have visible area.

Ten reviewers covered reward handling, trial behavior, platform and test scope, alternate access routes, drawing regions, SwiftUI compatibility, accessibility, controller behavior, UI tests and catalog permutations. A disposable controller harness used the real storage and drawing engine with display substitutes. It saved strokes on both Premium pages, checked expiry and recovered undo history after reactivation. An independent model sweep passed 10,227 dates in seven time zones, 15,360 combinations of access and saved state, and 33,624 layout configurations. These checks do not render SwiftUI.

### Apple checks still needed

Run `bash Scripts/check-mac.sh` on a Mac with iPhone and iPad Simulators. Check both tab implementations where supported.

1. Swipe horizontally across **Today & themes**. Scroll vertically from a card, rotate, then try Split View, VoiceOver and the largest text size. Check the next card peeks into view and labels wrap. Try Browse → Animals, return and open a free print.
2. Skip an ad, then complete one. Verify only that print unlocks. Cross local midnight with a sheet open and verify the reward matches the original print. Relaunch with `-DappleDisableTestAds` and verify earned pages in Search.
3. Dismiss a locked drawing and confirm it stays locked. Start the preview from the drawing, color and quit. On relaunch, start the preview from Home and resume the saved drawing. Verify both the trial terms and the active state. Release should offer no test grants.
4. Visit each feature and go back. Check Cozy results, today’s journal and the palette editor. Confirm the last feature clears the dock.

## Search, tab selection and opening artwork · 25 December 2026

This revision starts at `17d7b804e5ed`. The grid, subject picker and level filters now live in **Search** beside the dock. Earlier entries below describe their original builds.

Swift 6.1.2 on Linux passed 130 portable tests in Debug, Release and Address Sanitizer with leak detection disabled. All 49 artwork checksums matched. The scalar and vector ink test matched 3,200 strokes under Address Sanitizer and Undefined Behavior Sanitizer. The project inventory and Swift syntax checks passed, including a separate parse of the iOS 26 paths. The Linux controller harness with UIKit, display and GPU substitutes passed 16 tests, including recovery, access failure, duplicate opens and stale transition callbacks.

With generated files from the previous build, all 13 authorized drawings were searchable by title and replayed with identical pixel checksums. Seven included redo-only history. The fixture retained three pins, both simulated unlocks and tool settings. Both builds read the same journal, book cover, highlight, exhibition and palette files. No user documents were involved.

The opening tests map both columns to Fit for every drawing at two text sizes across six phone, tablet and split-window sizes. Additional cases cover invalid, partly visible, offscreen and pre-rotation frames. A separate sweep exercised 92,664 fallback dock and header configurations, including 555,984 tab centers in both layout directions. These are geometry calculations. UIKit determines the actual tab sizes and motion on iOS 26 and later.

### Mac and device checks still needed

From this directory on a Mac, run `bash Scripts/check-mac.sh` with iPhone and iPad Simulators installed. To check one destination, use the **Dapple** scheme and **⌘U**. The script also checks a legacy phone when installed.

1. Launch Home. Verify the last content is the optional bonus when offered. Scroll to confirm there is no grid. Open **Themes → Animals** and return. Visit **Library → Projects**, then Search. Verify the original section is still selected after going back. Library should have no drawing total.
2. In Search, try **Animals**, **Levels → Hard**, **Themes**, then type “bear”. Open Bread Day, draw and close. The query, filter and location should survive. Clear the text and try both columns after scrolling. Test with the keyboard visible, a locked bonus, a long save and a damaged save.
3. Check a page from Search, Library, Continue, a highlighted book and the Journal. The paper should lift from the visible print, stay upright at Fit and reveal controls without a second jump or flash. Check rotation while loading, interruption and first strokes with a finger and Pencil. With Reduce Motion or VoiceOver, expect direct opening and a Back action that names the source.
4. Tap and drag between tabs in Light, Dark and Pastel, with Reduce Motion on and off. Inspect the iOS 26+ selection bubble, separate magnifier, instant page changes, small labels, 44-point minimum hit areas and bottom placement. Repeat in iPad Split View, compact landscape, large text and on the iOS 17–18 fallback.

## Quick Journal, landscape Studio and editor controls · 24 December 2026

The revisions start at `c0b4aef2c0e5`. Swift 6.1.2 on Linux passed all 126 portable tests in Debug, Release and Address Sanitizer with leak detection off. The 49 artwork checksums matched. The scalar and vector brush check matched 3,200 strokes under Address Sanitizer and Undefined Behavior Sanitizer. The separate Linux controller harness described below passed 14 tests with display, GPU and UIKit stand-ins.

A two-way file check used generated data. This revision opened a personalized cover, highlight, exhibition, palette, saved reflection and pending edit from the preceding commit. The earlier engine read them again after discarding the edit and saving a color-only entry. A separate fixture replayed all 13 earlier drawings with matching pixel checksums, including seven redo-only histories. No user documents were used.

The layout sweep checked 92,664 dock and header configurations and 123,552 shelf cases. For a 1194 × 834 window with 664 points available inside Studio, the computed art and book widths are 175 and 187 points. For a 1194 × 734 designer workspace, the cover fits at 508.32 × 706 points next to a 358-point inspector. These calculations do not measure rendered SwiftUI views.

### Mac and device checks still needed

Run `bash Scripts/check-mac.sh` from this directory on a Mac. Use the Dapple scheme for individual checks.

1. **Studio → Add Entry**. Save a mood without art or writing. Keep a color-only draft and relaunch. Attach and remove artwork, draw, return, add a reflection and save. Cancel an edit and check the original in Entries, Calendar and Look back. Check the app switcher hides private notes.
2. **Studio → My Bookshelf → book → cover**. In landscape, try a highlighted book and change the cover print using the inspector. Verify the live jacket stays visible while the panel scrolls. Rotate, resize in Split View and test accessibility text sizes. Check the preview entitlement and cancel without changing the saved book.
3. **Home → Bakery Nap**. Hold Brush, switch previews, then tap the down arrow. Repeat by pulling the arrow down at least 24 points. Check Adjust, Move and Colors, a continuous first stroke with the tray open, Undo/Redo, Fill and Fit. Verify wheel and slider drags keep their trays open. Repeat with Reduce Motion, Increase Contrast, VoiceOver and Pencil on supported hardware. Check that only the dock indicator moves when changing tabs.

## Home, Library and personal Studio · 23 December 2026

This change starts at `50c105b9e5a2`. The older sections below describe previous builds. That build had Home, Library and Studio, with discovery on Home.

Swift 6.1.2 on Linux passed 120 tests in both Debug and Release. All 49 artwork checksums matched. A separate sanitizer run compared 3,200 strokes across the five brushes. The Linux checks cover the Swift engine, atomic Studio files, local calendar calculations, color sampling, entitlement changes, legacy saves, responsive layout calculations and the Xcode source inventory. `bash Scripts/check-source.sh` checks the project, parses Swift, verifies artwork checksums, runs strict concurrency checks on the engine and runs Release tests. Use `swift test` for Debug and `bash Scripts/check-ink.sh` for the vector and scalar drawing comparison.

A separate Linux harness passed 14 controller tests. It exercised the actual `Bookshelf`, `PersonalStore` and `Studio` controllers with the bundled guides. It substituted a blank print and stand-ins for UIKit, the image display and GPU. It covered opening from a private draft, saving, returning, cold reopening, removing the containing book and entry without erasing marks, and ordering draft autosave before explicit discard or save. The harness was kept outside the app. Its results do not validate Apple frameworks.

### First Mac pass

Run `bash Scripts/check-mac.sh` here with iPhone and iPad Simulators installed. It builds the Release Simulator app and runs the Dapple scheme in Debug with disposable test directories. The UI tests save screenshots in the result bundles. To check one device, open **Dapple.xcodeproj**, select **Dapple** and that Simulator, and press **⌘U**.

1. On a compact iPhone and a landscape iPad, verify the single three-tab dock, instant content switches, the fixed gear and the bottom of the scroll view. Repeat with large text, VoiceOver, Reduce Motion and increased contrast. Check Light, Dark and Pastel.
2. Save and remove a favorite. A drawing with personal history must remain in Library → Projects. Change a filter, draw, close, undo to zero, close, relaunch and check Redo.
3. Open Today, add an entry, choose colors, attach a drawing and color it. Return to the draft, add a reflection, save, edit and delete. Also save a mood alone and reopen a color-only draft after a cold launch. Verify that suggested artwork stays unlinked until chosen. Check Calendar, Look back, the app switcher privacy mask, and the original drawing after deletion. The Simulator checks the backup exclusion. The file protection assertion runs only on physical hardware. Use a locked device with a passcode to verify it.
4. Create a book, reorder its pages, try a custom cover, restore a standard cover and save. Highlight it. Rotate while reading. Turn on the Debug Premium preview, save a third book and a custom exhibition, then turn it off. Open the existing content and verify that editing a title or removing a book still works.
5. Reuse a saved palette in the editor and try sampling completed artwork. Check exported PDF page order and colors, and the year print without reflection text. The test preview must never start checkout or deliver a live ad.
6. On hardware check finger and Pencil drawing, haptics, tray transitions, clipping, Fill, Fit, zoom and history in a Release-style run. Use Instruments for touch-to-ink and hitches. The earlier UIKit color warning has no confirmed cause.

## Library and dock spacing · 23 December 2026

The phone screenshot showed labels and symbols colliding inside the tab bar and filters visible behind it. iPhone and iPad now use the same SwiftUI controls. The scrolling region ends above the dock. A returning Library uses available height for the cover and two preview tiles.

Swift 6.1.2 on Linux passed 108 tests in Debug and Release. At 414 × 896 points with 48 and 34 point safe areas, the layout model gives each tab a 99⅓ × 56 point target and leaves 24 points between the bonus row and the dock. These are calculated measurements. The screen render uses simulated system controls.

The current equivalent in the Dapple scheme is **DappleUITests/testReturningHomeKeepsContinueAboveCarousel**. It saves a Window Seat stroke in a temporary book, relaunches, measures the returning layout and slides to Studio. Run **testGalleryDockSelectionAndReselection** and **testLargestTextDockAndFreshStudio** for light, dark, large text and rotation checks. Check label separation and VoiceOver on a phone as well.

## Centered iPad controls · 22 December 2026

The two control rows use the safe area's midpoint when the window has at least 540 × 480 points available. The four header groups have equal gaps. Each bottom action gets the same width, from 80 to 100 points. A 28-point gap separates the tools and history. Only the single Show Tools button stays in the corner during focus. The fitted page stays clear of both rows and the largest applicable menu, so tall pages can appear smaller in landscape than in the former side-column layout.

The regression test reproduced the previous offset and the 6-point gap between Fill and Hide. On Linux, Swift 6.1.2 passed 104 portable tests in Debug, Release and AddressSanitizer builds with leak detection disabled. An additional geometry sweep covered 87,696 combinations of seven paper sizes, window dimensions, insets and text modes. It checked 192,192 spaces between controls for input. A separate comparison against `c57523271d0b` found identical control, menu, Fit and Fill geometry in 520 iPhone cases.

On a Mac, run **DappleUITests/testFillDrawAboveControlsAndRestoreFit** on a full-screen iPad Simulator. Check the upper and lower edges of the control groups in portrait and landscape, both at Fit and after restoring tools in Fill. Then run **testAnchoredBrushStripColorShortcutAndHistory** to check the five brush previews and stationary history buttons. The landscape Harbor Nap video is a separate simulation. The catalog and saved drawings are unchanged.

## Upright canvas · 22 December 2026

New and resumed drawings start at 0° in both Paper and Fixed modes. Fit and Center restore the same upright sheet. Turning the paper by hand still works in Paper mode. Changing device orientation preserves an intentional turn. Fill keeps its existing edge-to-edge crop. The change affects the viewport only. No drawing or save format changed.

The new regression test reproduced the old −2.86° angle before the fix. On Linux, Swift 6.1.2 passed 102 portable tests in Debug, Release and AddressSanitizer builds with leak detection disabled. All 49 artwork files matched their checksums. A separate geometry check covered 3,360 combinations of viewport, safe area, text size and paper, including the 13 catalog pages and a synthetic wide sheet.

To capture the real iPad screens, run **DappleUITests/testScenicPagesOpenInLandscapeAndReturnToFit** on a full-screen iPad Simulator in Xcode. It opens three scenic pages from Library search, attaches opening, Brushes and Fill screenshots and compares the restored Fit pixels. The separate Metal test checks upright and manually rotated rendering. Both need an Apple runtime. The preview renders used a 1194 × 834 point layout, simulated 24-point top and 20-point bottom insets, the Swift layout and CPU painting code, and reconstructed controls.

## Pinned Settings and inline filters · 22 December 2026

Starting from `de43d9b2d322`, the browsing header sits above the scroll view. Settings stays in the same corner in Library, Favorites, Studio and Search. The subject and level rows share one space. Choosing a subject from the Themes tile also keeps the previous difficulty available when switching back.

Swift 6.1.2 on Linux passed 101 portable tests in Debug and Release and checked all 49 artwork hashes. Tests cover the shared header width, tab changes, remembered filter choices and independent search state. The preview video and PDF use concept renders. They do not verify native rendering or touch input.

Run `testPinnedSettingsAndInlineLevels` with the Dapple scheme on iPhone and iPad. Compare the gear before and after scrolling to the last row. Open Settings from a search result and return to the same query. Switch Animals → Levels → Hard → Themes and check that Animals is still selected. Repeat in landscape, with larger text and with Reduce Motion. On narrow screens the filter names may scroll horizontally while the switch stays available.

## Curated Library · 22 December 2026

This pass starts at `623c818bf2208804c8a9d8d451604e03dedabf97`. It keeps the same drawing engine, app identity, storage and test-ad receipts. The earlier sections record older layouts, including the former Settings tab and cover.

On Linux, Swift 6.1.2 passed 94 portable tests before the change and 97 after it in both Debug and Release. All 49 artwork hashes matched. The separate ink check matched the scalar and vector output for 3,200 strokes with AddressSanitizer and UndefinedBehaviorSanitizer enabled. Coverage includes the fresh Library, redo-only work, recovery, duplicate daily and bonus routes, subjects, levels, credit search, and 250 combinations of window size and bottom inset. The layout tests use proposed dimensions. They cannot establish the rendered bounds of a system tab bar.

### Apple checks for this version

Run **⌘U** with the Dapple scheme, or run `bash Scripts/check-mac.sh` on a Mac with iPhone and iPad simulators installed. The UI tests use separate temporary books. Before using the device build, check the following.

1. In a fresh Debug book, verify the top-right gear, free Today, Themes and Moonrise Cove in order. The first edit should introduce Continue. Undo that edit, relaunch, then redo it from Continue. When editing Today, look for a single Continue card marked Today.
2. Choose **Themes → Animals**. Check that the Library scrolls to the subject filters. Choose **All** and **Levels**. Check the two-column layout, full illustrations, title and studio credit, then scroll until the last caption clears the dock. Open a drawing and return to the same filter.
3. Search from Library, Favorites and Studio. Open and close a result, verify the query, then close Search and check the original list. Open Settings, change appearance and go back to the same tab. Try a skipped and a completed simulated ad for each reward.
4. Check portrait, landscape, iPad Split View, large text, VoiceOver, Reduce Motion and Increase Contrast. The three tab targets and separate Search control must each be at least 44 pt. The pill and Search should share a centerline above the home indicator. Try the home gesture and verify that a tab change never slides or dissolves the page. Check the native iPhone bar and the iPad and iOS 17–18 fallback separately.

## Gleam design and interaction pass · 22 December 2026

The baseline is `0e5b7aa9fbb14ad604cfa943710d320fe189870f`. Gleam keeps the Dapple scheme, bundle identifier and storage root. The PDF studies are concept renders. The following checks ran on Linux with Swift 6.1.2.

| Stage                         | Passing portable tests | Main check                                                      |
| ----------------------------- | ---------------------: | --------------------------------------------------------------- |
| Starting project              |                     87 | Baseline engine, storage and resources                          |
| Identity and motion           |                     87 | Project membership, name, icon and 49 resource checksums        |
| Library, Favorites and Studio |                     88 | Adaptive cover layout and browsing                              |
| Editor                        |                     91 | Preview cache, tray bounds, exposed ink and history             |
| Color                         |                     94 | Wheel mapping, edge cases, checkmark contrast and touch targets |

Run `bash Scripts/check-source.sh` for the Release suite. All 94 tests also passed with AddressSanitizer and leak detection off. The scalar and vector C paths matched over 3,200 synthetic strokes in `bash Scripts/check-ink.sh`. The CPU probe in `bash Scripts/profile-core.sh` reproduced the same pixels after cold redo. Its timings exclude Apple touch delivery, display and GPU work.

Additional checks used disposable harnesses outside the app. Eight controller tests passed with substitutes for UIKit, the image loader, cover and GPU. They used the real controller, region map, drawing and save code. A geometry sweep checked 24,920 combinations of window, paper, tilt and text size. It covered fitted paper clearance, full-window Fill, control bounds and target sizes. It cannot establish SwiftUI text fit. The previous Dapple code wrote 39 marks across 13 pages. Gleam read the same pixels, redo history, completion state, preferences, favorites and simulated rewards. All 68 files remained byte-identical after opening.

### First run on a Mac

Extract the ZIP and open **Dapple.xcodeproj**. Choose **Dapple** and an iPhone 16e Simulator, then press **⌘R**. Repeat on iPad. For automated checks and screenshots, run `bash Scripts/check-mac.sh` from the extracted folder with iPhone and iPad runtimes installed. Tests use disposable books. Keep your existing installation if it contains drawings.

1. Open Bakery Nap from Library. Look for a steady cover during loading and a short reveal when the editor is ready. Return from a search or a scrolled Studio and check the same position and filter. Tab destinations should change immediately.
2. Switch among all five brushes, Adjust and Color. The page and Undo/Redo should stay put. Tap exposed paper to dismiss, then repeat with a stroke. Test Fill, Fit, rotate and reopen. Check the compact strip, the wide iPad list and Split View.
3. Select a shade, drag from the wheel center past its rim and draw. Verify the first stroke, the readout, Recent and the color after relaunch. Repeat with a background interruption. Check the slider alternative at large text sizes and listen to VoiceOver labels.
4. Check Light, Dark and Pastel over busy and empty paper, with Reduce Motion, Reduce Transparency and Increase Contrast. Check the material fallback on iOS 17–18 and native glass on iOS 26 or later.
5. On physical hardware, compare rapid finger and Pencil marks with the trays closed and open. Check one response per changed preset and silence during wheel drags or with haptics off. Use a Release profile in Instruments for hitches and touch-to-ink observations. Record the model, OS and build.

## Gallery and editor fixes · 20 December 2026

This pass starts at `6db1f54b1d3a` on `codex/dapple-gallery-dock`. Earlier results below describe their respective revisions. The starter filtering change intentionally supersedes the earlier gallery comparison. Page files and their history format are unchanged.

Swift 6.1.2 on Linux passed 87 portable tests in Debug, Release and AddressSanitizer builds. The sanitizer run disabled leak detection. All 48 artwork checksums matched. The scalar and vector ink probes matched over 3,200 strokes. Ten additional controller tests passed with substitutes for Apple framework services. A local harness exercised tab routing, reselect, motion settings and selected bounds with simulated UI components. These checks cover logic only.

With a tray open, the app waits for 2 pt of Pencil travel or 4 pt of finger travel before starting a stroke from the saved touch. Ordinary drawing starts immediately. Synthetic contacts through the touch handlers covered 180 drags, 180 taps and 180 cancellations, including moves delivered on lift. The thresholds still need a comfort check with real hands and Pencil.

### Check in Xcode

Run **⌘U** on the Dapple scheme. With iPhone and iPad Simulators installed, `bash Scripts/check-mac.sh` runs both and includes an iOS 17–18 phone when available. The script reports missing runtime coverage. UI tests use a disposable book and attach screenshots to the test results.

1. On iPhone with iOS 26 or later, tap and drag between tabs and reverse direction. Record a switch. The destination should replace the page immediately on selection, without a fade or slide. Check the system indicator, press feedback and home indicator clearance. Repeat with Reduce Motion on. On iPad and older iPhones, check the floating dock in both orientations, including Split View on iPad. Only its selection highlight should animate, and it should snap with Reduce Motion.
2. Try the largest text size, Increase Contrast and both appearances. Check for four readable labels, a minimum 44 × 44 pt target, a highlight aligned to the selected control and the system large content viewer. In Settings, Light should remain light and Dark should remain dark under either appearance. System should show both.
3. In a fresh book, check that Studio and Favorites → In progress are empty. Open Bakery Nap from Favorites → Unstarted. With VoiceOver, confirm the editor announces **Back to Favorites**. Repeat from Library and Studio after making an edit. Undo all marks, close and relaunch. The page should remain resumable with Redo available.
4. Open Brushes, Adjust or Colors. Tap exposed paper to dismiss without adding a mark. Reopen and drag immediately with a finger, then on hardware with Pencil. Check the first contact, pressure and clipping across an outline at Fit and after zooming or rotating. The sheet should stay put. Confirm one Undo removes the entire stroke, two fingers move the paper without painting, and Fill still leaves only Show Tools.

## Expanded native book · 17 December 2026

The [source baseline](https://github.com/tiualvin/beyond-every-art/tree/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple) provides the twelve free drawings and Library, Favorites, Studio, Settings and editor behavior. The free daily selection, optional Moonrise Cove, Pastel, Dawn and Dusk extend that baseline. The Library now loads small page indexes and uses a serial preview cache. The editor opens only one full drawing at a time. Fill removes the entire tool and history surfaces, leaving a single Show Tools control.

| Local check           | What ran                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| --------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Swift package         | 83 portable XCTest cases passed in Debug and Release on Linux. The core also passed complete concurrency checking with warnings as errors in Swift 5 and Swift 6 language modes using Swift 6.1.2.                                                                                                                                                                                                                                                                                    |
| Native state          | Nine additional Studio and Bookshelf controller tests passed in a disposable Linux harness using the actual models and disk writer. It substituted Apple UI, image decoding, thumbnail and GPU services.                                                                                                                                                                                                                                                                              |
| Artwork               | All 48 entries in the SHA-256 manifest matched. CanvasKit 0.41.0 reproduced all thirteen region maps, the seven transparent print layers and generated catalog. See [credits](CREDITS.md).                                                                                                                                                                                                                                                                                            |
| Pages and storage     | Tests exercised clipping, undo, cold reopen and redo independently across all 13 drawings. Other tests cover version-one compatibility, wrong guides, interrupted saves, recovery, stale menu edits and reopening after completion.                                                                                                                                                                                                                                                   |
| Free and bonus access | Tests covered rotating the free selection at local midnight, gallery/search routes, separate device receipts, duplicate and stale outcomes, skip, interruption, simulated errors, failed writes and reopening earned work with offers disabled.                                                                                                                                                                                                                                       |
| Project               | The checker found 39 app source files including C and Metal, 34 bundled resources, 13 unit-test source files and one UI-test source file. Swift parsed the app and suites targeting both iOS Simulator architectures and arm64 iOS. Linux stand-ins checked gallery view expressions and Metal callback selection. These checks cannot validate Apple API availability, linkage or rendering.                                                                                         |
| Memory                | All 83 tests passed under AddressSanitizer with process leak detection disabled. With leak detection enabled the Linux XCTest process reported allocations at exit. After releasing the retained store fixtures, the remaining direct traces led to XCTest wait and fulfillment code. The standalone Swift and C CPU workload passed with leak detection enabled. A standalone 3,200-stroke scalar and vector comparison also passed AddressSanitizer and UndefinedBehaviorSanitizer. |

An independent comparison ran the original React catalog code and the Swift gallery on identical data from #270. All 2,016 combinations of tab, subject or difficulty, sort, query and saved state matched by drawing ID and order. All three featured choices matched. The original 35 Node tests also passed. This comparison covers the free catalog. The optional rewards have separate tests.

A dry run of the Mac script used a synthetic device inventory and command stand-ins. It chose the iPhone 16e and 11-inch iPad, rejected an empty inventory, detected a skipped Metal test and a missing reward test, and propagated build failure. Actual Simulator launches remain outstanding.

A separate optimized Linux run used the same 200-stroke workloads at 375 × 647 and 1194 × 790 points. The 95th percentile for four synthetic move samples was 1.47 and 1.39 ms at default sizes, or 3.18 and 2.78 ms with a 56 pt Wash. Full replay took 1,187 and 727 ms. Checked cached replay took 151 and 126 ms. Each replay matched the original pixels. These timings exclude display work, touch delivery and physical-device scheduling.

### Additional checks on a Mac

1. On the default Debug scheme, verify the twelve free pages, the daily page and one large featured action. Search for “vase” in Easy, pin the result, open it from Favorites, draw, mark it finished in Studio, edit it again and reopen it after a quit.
2. In Settings, choose Pastel and set Fixed, gesture tips, haptics and a starting palette. Verify them on the next drawing and after relaunch. Try the largest accessibility text size, iPad Split View and both orientations.
3. Select Dawn or Dusk. Start the simulated ad. Try Skip, Simulate error, closing the sheet and backgrounding the app on separate attempts. Confirm both themes stay locked. Complete one attempt and switch between both themes. The bonus page should still be locked.
4. Scroll to the bonus at the end of Library → All. Complete a separate test ad for Moonrise Cove. Color it, close, relaunch with `-DappleDisableTestAds`, and check the drawing, undo history and both earned themes. Use a fresh disposable Simulator book to check a clean Release build with no offers.
5. Tap Fill in the editor. Check that Undo, Redo and all controls except the floating brush disappear. Draw across their former positions, restore tools, undo and choose Fit. Repeat on the phone and tablet. The Xcode UI and Metal test suites include regressions for these paths.

The sections below retain the earlier one-page measurements and review history. The expanded book uses per-page native indexes and adds optional local test receipts.

## Full-window editor and Liquid Glass · 17 December 2026

This update follows the Simulator fix at `4c62f71`. This earlier revision kept the one-page Library, save format, signing configuration and minimum OS unchanged. The editor uses the full window for rendering and input. Fit alone uses the smaller rectangle that protects a visible sheet from an open tray. The Metal parameters now occupy four aligned vectors (64 bytes) on both the Swift and shader sides.

- **Portable checks.** The interaction suite covers all four filled corners, safe control placement, a real stroke with Stay inside the lines in the former gap, an open tray blocking contacts, visible and hidden tool hit targets, rotation, resizing and return to Fit. A separate Linux geometry sweep exercised 5,580 combinations of window dimensions, synthetic insets and text size. It checked 22,320 filled corners. These are layout calculations.
- **Materials.** `App/Chrome.swift` gates Liquid Glass on a Swift 6.2 or newer compiler and iOS 26 or newer. A Linux harness tested the material selection logic against stand-ins for modern, older-runtime and older-compiler paths. This did not link SwiftUI or validate the optical result.
- **Apple checks to run.** From the Library, open Bakery Nap, tap Fill and restore the tools. Draw 36 points above the brush button in portrait and landscape. Hide and restore the tools, undo and tap Fit. Repeat on iPhone and iPad, including Split View. Try the default appearance, Reduce Motion, Reduce Transparency and Increase Contrast. Check an iOS 17 or 18 destination for the fallback and an iOS 26 or newer destination for native glass. Confirm that controls remain readable over both ink and blank paper.
- **New native tests.** The UI test compares the paper frame against the app window, samples visible ink in the former gap and verifies that hiding the controls preserves the drawing. The Metal test samples the edges and toolbar band at 2x and 3x. The software test compares visible and hidden chrome with the same filled pose. Running these tests requires Xcode.

## Xcode 27.3 Simulator correction · 17 December 2026

The reviewed project at `4a1cabd` failed to build for an iPhone 16e Simulator on the call to `addPresentedHandler`. Simulator builds now omit that callback and the read of `presentedTime`. Both paths still call `present` and `commit`. In Simulator, **Ink submitted** identifies a submission containing paint changes from input. Only a device reports **Ink presented** and **Paper presented**. A zero presentation timestamp is ignored.

On Linux, Swift selected the conditional branches for arm64 and x86_64 iOS Simulator and arm64 iOS. A local test of the selected code with a simulated Metal interface reproduced the original missing member and passed with the fix. It checked submission order, pending input and dropped frames. A real Xcode build and launch remain unverified here. To repeat the original check, open the corrected project, select **Dapple → iPhone 16e** in Xcode and press **⌘R**.

The same build warned about capturing a non-Sendable disk writer. A Swift actor now owns the opened store and serializes saving, verification and recovery. The save format and location are unchanged. The core compiled in Swift 5 and 6 language modes under Swift 6.1.2 with complete concurrency checking and warnings as errors. All four save-queue tests passed in 20 consecutive runs, including a transfer of a book with a damaged index. The app still uses Swift 5 language mode. A separate strict check of the Linux controller harness reports existing sendability warnings for the undo and redo tasks.

## Earlier one-page checks

| Check                      | Result                                                                                                                                                                                                                             |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Original source            | 35 of 35 Node tests passed in an isolated export of the pinned `apps/dapple`.                                                                                                                                                      |
| Apple engine               | 63 of 63 portable XCTest cases passed in Debug, Release and AddressSanitizer builds. Swift process leak reporting was disabled for that sanitizer run.                                                                             |
| Controller                 | Four additional editor tests passed in a temporary Linux harness using the actual Studio controller, guide, paint engine and disk writer. Apple artwork decoding, display, haptic and lifecycle services used test doubles.        |
| C engine                   | Strict C17 compilation passed. A 3,000-stroke comparison of scalar and vector builds passed AddressSanitizer and UndefinedBehaviorSanitizer.                                                                                       |
| Artwork                    | JPEG, JSON paths and icon matched the original hashes. Sampling all 1,733,400 pixels with CanvasKit 0.41.0 reproduced the packaged mask exactly.                                                                                   |
| Native clipping adjustment | A separate test on the right doughnut checks ink, a broad wash, erasing and replay. The Apple adjustment changes 598 region labels in memory. See [Credits](CREDITS.md).                                                           |
| Layout and input           | The portable tests cover 14 viewport and safe-area combinations at standard and larger type, a zero-size transition, synthetic fingers and Pencil force, cancellation, pinch, turn, Fit, lock, tool options and two-finger reveal. |
| Project                    | The project graph, resource membership, scheme XML, plists, module import and Swift syntax were checked. Simulated device inventories exercised the Mac script’s selection and failure paths.                                      |

See the [review report](REVIEW.md) for the ten investigations. One permission test runs only on Linux. The earlier project had 25 application source files, including the shader and C kernel, eight unit-test source files and one UI-test source file. The test suite checks damaged marks and indexes, missing caches, previous-generation recovery, write failures and retry, redo through a cold reopen, and the newest pending state during a 500-edit burst.

### Portable timing sample

The CPU probe ran three times on a four-vCPU Debian 13 x86-64 instance with a Xeon Platinum 8573C, Swift 6.1.2 using `-O`, and Clang 17 using `-O3`. Each run simulated 200 strokes apiece in safe areas of 375 × 647 and 1194 × 790 points. Each stroke had 32 moves grouped into eight batches. Full and cached replays both matched the original pigment pixels exactly in every run.

| Work measured                                        | Range across six trials |
| ---------------------------------------------------- | ----------------------- |
| Four moves with default brushes, 95th percentile     | 0.95–1.06 ms            |
| Four moves with a 56 pt finger Wash, 95th percentile | 1.99–2.81 ms            |
| Read 200 saved strokes                               | 19.62–26.21 ms          |
| Rebuild all 200 strokes after reading                | 682–775 ms              |
| Verify a cache and replay the final 16 strokes       | 78–115 ms               |

A separate 56 pt Wash trial across the same awning compared finger and simulated Pencil input. Each of three runs used 128 four-move batches per condition.

| Simulated input      | Freehand, 95th percentile | Stay inside the lines, 95th percentile |
| -------------------- | ------------------------- | -------------------------------------- |
| Finger               | 2.11–2.67 ms              | 1.02–1.07 ms                           |
| Pencil at 0.50 force | 2.29–2.45 ms              | 1.06–1.15 ms                           |
| Pencil at 1.00 force | 5.08–5.47 ms              | 1.28–1.33 ms                           |

The slowest wall-clock batches reached 5.49 ms with default sizes and 34.94 ms with the largest Wash. The cause of the outliers is unresolved. These figures cover CPU work in a shared Linux environment. They exclude UIKit, GPU upload, display presentation and the platform’s scheduling of real contacts. They cannot establish the experience on a phone or tablet.

### Design reference access

The exact 12 private Library IDs were requested. Library supplied extracted text for the approved split toolbar, compact refinement, before/after, screenshot atlas including pages 133–134, all four detailed sections and the feedback brief. The Clean PDF yielded no useful text. The page-image requests and split-tray JPEG yielded image pointers without displayable pixels. The supported original-file downloads returned HTTP 403 on the restricted cloud network. The ZIP and reference images could not be inspected locally. The implementation uses the exact Git checkout, the approved interaction description and the larger-button instruction. A visual comparison against the original PDFs and JPEG remains open. Prior designs were references only.

## First check in Xcode

Open **Dapple.xcodeproj**, choose **Dapple** and an iPhone Simulator, then press **⌘R**. Use **⌘U** to run unit and UI tests. Repeat with an iPad Simulator. The UI tests start at the Library and use unique Debug-only test books. Hosted tests check decoded art, compare rendered pixels with the CPU compositor, and verify tilted, filled and zoomed renders with a high-frequency texture at 2× and 3×. A missing Metal device skips the GPU tests and leaves validation incomplete.

An optional command runs a Release Simulator build and Debug tests on installed iPhone and iPad Simulators. It prefers an iPhone 16e when available and an 11-inch tablet. The script flags missing suite results or skipped GPU tests. It prints the location of logs and `.xcresult` reports, including the UI screenshots. No personal team or physical-device destination is used.

```sh
bash Scripts/check-mac.sh
```

### What to look for

1. Open a drawing, return to the Library and choose the three dots → About this page. Record whether the display says **Metal** or **Software**, the model, OS and build. Test compact portrait and iPad landscape in Light and Dark.
2. Enter Bakery Nap. Draw rapid short curves and slow diagonals. Try the 56 pt Wash. Check for delayed first marks, gaps after a fast turn and pauses when lifting. Try Pressure on and off with identical settings.
3. Turn on **Stay inside the lines**. Cross two awning stripes and the right doughnut hole. Repeat with the eraser. A touch on a printed line should leave the undo count unchanged. Undo and redo both marks.
4. Hold Brush once and switch through all five previews. Select Wash at 34 pt and 42%, then Ink at 14 pt and 80%. Switch back and verify Wash retains its settings. The drawing and history controls should hold still. Tap outside to dismiss and check for stray marks.
5. Pinch, pan and turn, then rotate the device. Check Fit, Lock, Move, Hide and Show Tools. Try a two-finger reveal. Check larger text, VoiceOver options and focus return, Increase Contrast and Reduce Motion.
6. Undo once, close, quit and relaunch. Choose Continue and redo. Confirm the same drawing, starter setting, active brush, pressure and clipping settings. Repeat after backgrounding. Trigger a save failure in a disposable test book and check VoiceOver focus on Retry. Confirm the system picker exports a separate folder and leaves the conflicting book untouched.

### Physical checks still needed

With separately authorized device access, compare the same strokes and transitions in a Release build on a real iPhone and an iPad with Pencil. Check changing force, delayed force updates, palm rejection, cancellation, and one light hold haptic on supported hardware. The current stroke records pressure available at sample time. Taps and drawing should stay silent.

Use Product → Profile with Animation Hitches, Time Profiler and Points of Interest. Record the model, OS, refresh rate, build revision, display path, hitch durations and actions that trigger them. The `local.dapple.apple` signposts include **Contact began**, **Contact samples**, **Paper submitted**, **Paper presented** and **Ink presented**. The last reports time from the oldest pending touch that changed the paint layer to drawable presentation. Treat it as a timing proxy. Use high-frame-rate video for a physical touch-to-visible-ink comparison. No signing, upload or distribution is part of this handoff.

## Repeat the portable checks

Run from the extracted project directory with Swift, Clang and `shasum` available.

```sh
bash Scripts/check-source.sh
swift test
ASAN_OPTIONS=detect_leaks=0 swift test -c release --sanitize=address
bash Scripts/check-ink.sh
bash Scripts/profile-core.sh
```

For artwork maintenance only, point the following command at a tools directory containing `canvaskit-wasm@0.41.0`. It checks all guide rasters, transparent line drawings and generated catalog before the small native correction to Bakery Nap.

```sh
node Scripts/bake-regions.mjs /path/to/tools/node_modules --check
```
