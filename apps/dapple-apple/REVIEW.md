# Dapple Apple review

This record describes the earlier review at `4a1cabd`. The [current verification record](VERIFY.md) covers the later Simulator fix and full-window editor. The original shared clipping rectangle in item 6 now applies only to Fit.

16 December 2026 · Bakery Nap · iPhone and iPad

Ten reviewers independently inspected native revision `798e8daf82b193df6926eee554d69109eac638dd`. The changes stay under `apps/dapple-apple` on the local branch `codex/dapple-apple-offline`. The React Native baseline remains at `c649472ebe9d15ceacfa9dddd2831807242cb22e`.

**Three fixes matter most for someone coloring.** A tap that leaves the paint unchanged keeps Redo available. A second touch lets you move or regrip the page without starting a stray stroke. If the first save stops partway through, recovery can offer the completed marks in order with the original starter setting.

## What the reviewers found

| Review | Problem in the reviewed revision | Change and evidence |
| --- | --- | --- |
| 1. Xcode and native build | A 2D Metal blit supplied an image stride. Test configuration errors could go undetected. | Changed the 2D blit to a zero image stride. The project checker validates the actual targets, hosts and Debug configuration. Metal compilation and API Validation remain open. |
| 2. Brush engine | A blank 1 pt Pencil tap or an opaque dab over the same color could discard Redo. Holding harder could widen the incoming stroke and alter pixels on reopen. | The kernel tracks changed bytes independently of patch allocation. A pressure increase grows a local dab. Tests check exact replay and a pixel 20 pt behind the tip. |
| 3. Save integrity | A first-write interruption could leave complete marks outside the backup. A malformed foreign header and a later change to the backup could bypass safeguards. Repeated failed recovery attempts copied the entire archive again. | Write an ordered, checked recovery index first. Verify both indexes, reject ambiguous page identities and reuse a completed archive across retries. Tests include a partial first save, duplicate IDs, a changed backup and three read-only retries. |
| 4. Touch and Pencil | Lifting one finger froze the remaining contact. Simultaneous lifts could scale the page differently depending on order. A moving zero-force Pencil lift filtered pressure twice. | Reanchor remaining contacts and apply final positions as a group. A synthetic 0.10 → 1.00 → lift trace now produces 0.10, 0.60, 0.60. Delayed Pencil corrections need separate work and device testing. |
| 5. Metal and software rendering | A temporary drawable failure disabled Metal across opens. Software recalculated the whole page for one dirty tile. Sampling changed abruptly during zoom. | Gate presentation on scene activity, retry and re-upload after errors, and allow Metal on resume. Update changed regions in software and fade the Metal sampling offsets. Incremental software frames matched full composites. The new offscreen Metal tests await Xcode. |
| 6. Layout and gesture transitions | Rotating through a zero-size view could turn a 0.91 scale into 4.0. Split View could change zoom after a round trip. A tray could cover a new mark. | Preserve the last requested pose across transient layouts. Rendering and new strokes share a reserved workspace while tools are shown. Tool taps no longer stop Fit midway. Portable geometry tests cover the reported cases. |
| 7. Accessibility | Hiding Move could silently switch to drawing. Large text removed color feedback. A save warning could overlap the page and leave VoiceOver focus behind. | Keep Move active, show the current swatch, expose live spoken values, use native sliders in scroll views, and place Retry in the header. Hardware keyboard and VoiceOver behavior still need Apple testing. |
| 8. Editor state and lifecycle | Choosing a color from Erase left the next stroke erasing. Suspension could release background time before an undo or recovery completed. A disk conflict could loop through Retry. | Restore Brush and remember the color on dismissal. Keep pending operations covered through the final write. A conflict leaves the editor open and offers a separate native copy through Files. Four controller cases passed with Apple UI doubles. The picker remains untested. |
| 9. History and memory | An uncached Redo rasterized on the main actor. A single JSON copy of a long history caused a memory spike. A fixed 16-stroke checkpoint could fail on broad washes. | Prepare missing tiles privately, then apply them only to the matching drawing. Stream the prefix checksum and accept a shorter contiguous undo tail. Reuse a matching prefix after later edits. Bound reads of oversized caches. |
| 10. Test coverage | UI tests accepted default settings even if several controls did nothing. The performance workload missed large full-pressure strokes. | Assert brush, color, toggle and relaunch values. Compare neighboring awning stripes with clipping on and off. Exercise the full force and clipping matrix. Six intentionally faulty Xcode configurations failed the checker. |

## Measured on Linux

These measurements used Swift 6.1.2 and Clang 17 on the same shared x86-64 cloud host. They exclude Apple frameworks, display presentation, Pencil hardware, haptics and frame pacing.

- **Cold Redo.** The earlier implementation spent 269 ms synchronously rasterizing one 241-sample, 56 pt Wash mark at 0.72 pressure. Three revised runs took 194–205 ms for preparation and 1.31–1.61 ms for publication. The app prepares it off the main actor, keeps the page visible and waits before accepting another edit. All three runs matched the expected pixels.
- **Long history.** A separate optimized probe used 4,096 Ink marks of 120 samples each on Bakery Nap. Through cached reopen, the process high-water mark went from 338,020 KiB to 113,184 KiB. Cache creation measured 2,039 ms before and 24 ms after in one comparison. Appending one stroke reused the first 4,080 marks. These figures include the retained reference page used for pixel comparison.
- **Pixel equivalence.** The full C engine passed a 3,000-stroke randomized comparison with address and undefined-behavior sanitizers. Another 3,200 randomized Wash cases matched a scalar build under both generic x86-64 and host-specific optimization. The 25 preview images retained identical raw RGB output.
- **Rendering outliers.** The largest single four-move Wash batch was 34.94 ms. The cause remains unresolved. The raw runs in the ZIP under `Review/CPU-probe.txt` include maxima and percentiles.

## What remains

1. **Run the Apple build.** Open `Dapple.xcodeproj` in Xcode, select an iPhone Simulator and press **⌘R**. Use **⌘U** for tests, or run `bash Scripts/check-mac.sh` for both form factors. Check the shader, repeated foregrounding, rotation, Fit, clipping, mixer, VoiceOver and the system Files picker.
2. **Test actual Pencil force and haptics.** The renderer consumes coalesced samples and the pressure available at event time. It does not retroactively rerasterize a completed stroke when UIKit supplies a delayed force correction. Test changing pressure and palm rejection on an iPad. Use Instruments and high-speed video for actual frame and ink latency.
3. **Stress very long books.** Each completed save still writes a full history index. A long sequence of deep Undo operations may rebuild older prefixes after the bounded cache is exhausted. A different on-disk format or more checkpoints would need interruption and storage tests before adoption.
4. **Keep originals separate.** A native backup exported through Files contains a checked native book. There is no in-app import flow for that folder or for Expo saves. No legacy files, production code, hosted branches, signing credentials or store uploads were touched.

See `VERIFY.md` for the reproduction steps and design-reference access gap. Dapple remains a working name for internal testing.
