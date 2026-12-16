# Verification record

The native project was prepared on 16 December 2026 using a Linux cloud computer. The source baseline was [merged PR #270](https://github.com/tiualvin/beyond-every-art/pull/270) at `c649472ebe9d15ceacfa9dddd2831807242cb22e`. All changes are under `apps/dapple-apple` on the isolated local branch `codex/dapple-apple-offline`.

**Mac validation is outstanding.** This computer has no Xcode, iOS SDK, Apple Metal compiler, Simulator, Instruments, iPhone, iPad or Apple Pencil. The Apple framework calls and shader still need an Xcode build. No on-device frame rate, touch latency, haptic feel, VoiceOver behavior or visual smoothness has been measured.

## Checks completed here

| Check                      | Result                                                                                                                                                                                                                             |
| -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Original source            | 35 of 35 Node tests passed in an isolated export of the pinned `apps/dapple`.                                                                                                                                                      |
| Apple engine               | 38 of 38 XCTest cases passed in Debug, Release and AddressSanitizer builds. Swift process leak reporting was disabled for that sanitizer run.                                                                                      |
| Controller                 | Two additional editor tests passed in a temporary Linux harness using the actual Studio controller, guide, paint engine and disk writer. Apple artwork decoding, display, haptic and lifecycle services used test doubles.         |
| C engine                   | Strict C17 compilation passed. A separate synthetic stroke run passed AddressSanitizer with leak checking and UndefinedBehaviorSanitizer.                                                                                          |
| Artwork                    | JPEG, JSON paths and icon matched the original hashes. Sampling all 1,733,400 pixels with CanvasKit 0.41.0 reproduced the packaged mask exactly.                                                                                   |
| Native clipping adjustment | A separate test on the right doughnut checks ink, a broad wash, erasing and replay. The Apple adjustment changes 598 region labels in memory. See [Credits](CREDITS.md).                                                           |
| Layout and input           | The portable tests cover 14 viewport and safe-area combinations at standard and larger type, a zero-size transition, synthetic fingers and Pencil force, cancellation, pinch, turn, Fit, lock, tool options and two-finger reveal. |
| Project                    | The project graph, resource membership, scheme XML, plists, module import and Swift syntax were checked. Simulated device inventories exercised the Mac script’s selection and failure paths.                                      |

The project has 25 application source files, including the shader and C kernel, eight unit-test source files and one UI-test source file. The test suite checks damaged marks and indexes, missing caches, previous-generation recovery, write failures and retry, redo through a cold reopen, and the newest pending state during a 500-edit burst.

### Portable timing sample

The CPU probe ran three times on a four-vCPU Debian 13 x86-64 instance with a Xeon Platinum 8573C, Swift 6.1.2 using `-O`, and Clang 17 using `-O3`. Each run simulated 200 strokes apiece in safe areas of 375 × 647 and 1194 × 790 points. Each stroke had 32 moves grouped into eight batches. Full and cached replays both matched the original pigment pixels exactly in every run.

| Work measured                                    | Range across the six trials |
| ------------------------------------------------ | --------------------------- |
| Four moves with default brushes, 95th percentile | 1.13–1.25 ms                |
| Four moves with a 56 pt wash, 95th percentile    | 2.56–3.31 ms                |
| Read 200 saved strokes                           | 20–23 ms                    |
| Rebuild all 200 strokes after reading            | 811–956 ms                  |
| Verify a cache and replay the final 16 strokes   | 105–141 ms                  |

The slowest wall-clock batches reached 16.37 ms with default sizes and 21.27 ms with the largest wash. The cause of the outliers is unresolved. These figures cover CPU work in a shared Linux environment. They exclude UIKit, GPU upload, display presentation and the platform’s scheduling of real contacts. They cannot establish the experience on a phone or tablet.

### Design reference access

The exact 12 private Library IDs were requested. Library supplied extracted text for the approved split toolbar, compact refinement, before/after, screenshot atlas including pages 133–134, all four detailed sections and the feedback brief. The Clean PDF yielded no useful text. The page-image requests and split-tray JPEG yielded image pointers without displayable pixels. The supported original-file downloads returned HTTP 403 on the restricted cloud network. The ZIP and reference images could not be inspected locally. The implementation uses the exact Git checkout, the approved interaction description and the larger-button instruction. A visual comparison against the original PDFs and JPEG remains open. Prior designs were references only.

## First check in Xcode

Open **Dapple.xcodeproj**, choose **Dapple** and an iPhone Simulator, then press **⌘R**. Use **⌘U** to run unit and UI tests. Repeat with an iPad Simulator. The UI tests start at the Library and use unique Debug-only test books. The hosted Metal test checks the decoded art and compares rendered pixels with the CPU compositor after edits. A missing Metal device causes that GPU test to skip.

An optional command runs a Release Simulator build and Debug tests on installed iPhone and iPad Simulators. It prefers a compact phone and an 11-inch tablet. It prints the location of logs and `.xcresult` reports, including the UI screenshots. No personal team or physical-device destination is used.

```sh
bash Scripts/check-mac.sh
```

### What to look for

1. Open Page settings → About this page. Record whether the display says **Metal** or **Software**, the model, OS and build. Test compact portrait and iPad landscape in Light and Dark.
2. Enter Bakery Nap. Draw rapid short curves and slow diagonals. Try the 56 pt Wash. Check for delayed first marks, gaps after a fast turn and pauses when lifting. Try Pressure on and off with identical settings.
3. Turn on **Stay inside the lines**. Cross two awning stripes and the right doughnut hole. Repeat with the eraser. A touch on a printed line should leave the undo count unchanged. Undo and redo both marks.
4. Hold Brush once and switch through all five previews. Select Wash at 34 pt and 42%, then Ink at 14 pt and 80%. Switch back and verify Wash retains its settings. The drawing and history controls should hold still. Tap outside to dismiss and check for stray marks.
5. Pinch, pan and turn, then rotate the device. Check Fit, Lock, Move, Hide and Show Tools. Try a two-finger reveal. Check larger text, VoiceOver options and focus return, Increase Contrast and Reduce Motion.
6. Undo once, close, quit and relaunch. Choose Continue coloring and redo. Confirm the same drawing, starter setting, active brush, pressure and clipping settings. Repeat after backgrounding.

### Physical checks still needed

With separately authorized device access, compare the same strokes and transitions in a Release build on a real iPhone and an iPad with Pencil. Check changing force, palm rejection, cancellation, and one light hold haptic on supported hardware. Taps and drawing should stay silent.

Use Product → Profile with Animation Hitches, Time Profiler and Points of Interest. Record the model, OS, refresh rate, build revision, display path, hitch durations and actions that trigger them. The `local.dapple.apple` signposts include **Contact began**, **Contact samples**, **Paper submitted**, **Paper presented** and **Ink presented**. The last reports time from the oldest pending touch timestamp to drawable presentation. Treat it as a timing proxy. Use high-frame-rate video for a physical touch-to-visible-ink comparison. No signing, upload or distribution is part of this handoff.

## Repeat the portable checks

Run from the extracted project directory with Swift, Clang and `shasum` available.

```sh
bash Scripts/check-source.sh
swift test
ASAN_OPTIONS=detect_leaks=0 swift test --sanitize=address
bash Scripts/profile-core.sh
```

For artwork maintenance only, point the following command at a tools directory containing `canvaskit-wasm@0.41.0`. It checks the source raster before the small native correction.

```sh
node Scripts/bake-regions.mjs /path/to/tools/node_modules --check
```
