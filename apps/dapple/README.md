# Dapple

Dapple is a standalone Expo and React Native coloring app for iPhone, iPad and Android. It uses Skia for the paper, brush strokes and color wheel. The website and its pnpm install, CMS and deployment run independently.

## Run on a phone

Use Node 24. From `apps/dapple` run

```sh
npm ci
npm start -- --go
```

Open the QR code in Expo Go on the same network if your installed version supports Expo SDK 58. If you already have a development build from an earlier revision, rebuild it to include the new native modules. A JavaScript reload alone cannot add them.

For a local development build use `npm run android` with an Android SDK and emulator or connected device. On a Mac with Xcode, `npm run ios` opens the simulator. Use `npm run ios -- --device` with a configured Apple development team for a connected iPhone.

The `preview` EAS profile supports internal distribution once an Expo project and signing are configured.

## What to try

- **Library** has 12 drawings. Tap **Levels** next to search to browse Easy, Medium and Hard collections. Each has four pages. Search by name, subject or collection within a level. Tap **Levels** again to return to categories. Hold a drawing for page options. The featured page resumes your most recently edited unfinished drawing.
- **Favorites** lets you pin, remove, sort and filter drawings. **Studio** groups saved drawings by progress or collection. Use the three-dot menu to mark a page finished. Drawing on it again moves it back to In progress.
- **Paper** lets you move, pinch and twist the page with two fingers. Select **Move** to drag with one finger. Tap Move again or hold it to center, straighten, zoom or rotate. **Fixed** keeps the page still.
- **Fit paper** (four corners) appears after panning, rotating or zooming. It restores the whole page and leaves the controls visible. **Hide tools** (diagonal arrows) keeps the current view. Tap the floating brush or tap once with two fingers to show the tools again. Android Back and the screen reader action **Show tools** also work.
- Tap **Brush** to select it. Tap the selected button anywhere, hold Brush, or use the screen reader action **Show brush options**. Pick Pencil, Ink, Marker, Pastel or Wash. The tray stays open for **Adjust**. Each brush remembers its own size and opacity. **Pressure** and **Stay inside the lines** apply across brushes. **Close** or a tap outside the tray returns to drawing without a mark. **Undo** and **Redo** stay in a separate pill.
- **Pressure** changes width with a pen or finger. On screens without a force sensor, Dapple uses contact size when available, stroke speed and pauses. Switch Pressure off for a fixed width.
- **Stay inside the lines** applies to brushes and erasers. Start inside a shape, draw across its edge and lift before starting another shape. A stroke starting directly on a printed line is ignored. The setting starts off and follows you between drawings. Changing it leaves existing marks alone.
- The **Color** swatch opens the wheel, hue, saturation and brightness sliders, palettes and recent colors. Tap outside or use Done to draw at the same zoom and position. **Erase** removes color while preserving the printed linework.
- **Settings** controls Light, Dark or System appearance, default paper mode, gesture tips, haptic feedback and the starting palette. In the editor, a hold that opens options gives one light haptic on supported devices. Taps and strokes stay quiet.

The paper moves behind the floating controls. Dapple uses native Liquid Glass on supported iOS 26 builds, native blur on other iOS versions and a live blur target on Android 12 and newer. Older Android versions use a translucent surface. Reduce Transparency on iOS gives the controls a solid background.

## Artwork and local saves

Six illustrated pages join the six original line drawings. The app uses the supplied Dapple launcher icon and the illustrations, tab and tool icons and appearance previews from the iPhone and Android designs. The Window Seat and Moonlit Story covers and the paper backgrounds were reconstructed from the references. The [earlier Library and Paper prototype](reference/library-paper.html) is archived for comparison.

On a fresh install four starter pages and four favorites reproduce the examples in the designs. Choose **Hide starter colors** to start from the printed lines or **Show starter colors** to bring the example back. This changes only the underlying colors. Your brush and eraser strokes are kept separately. Moonlit Story shows an example cover and opens as line art.

Projects and preferences stay on this device in AsyncStorage. Existing pilot saves retain their drawing IDs, coordinates and original brush. Each new stroke records the brush, pressure samples and line setting so the canvas and previews agree after reopening. Each page saves independently, including eraser strokes and completion status. There is no account or cloud backup. Removing the app can remove your work.

The line guides in `assets/regions` ship with the app. After changing artwork, paper bounds or printed line widths, run `npm run regions` and review the affected pages. The generator traces connected areas of the paper and closes small gaps in scanned outlines. An open contour can still connect two areas. Check the edges and small details before committing regenerated guides, since saved strokes use their original starting point to find a shape.

## Verify changes

```sh
npm run typecheck
npm test
npm run regions -- --check
npm run export:native
```

The export produces Android and iOS JavaScript bundles and assets in `dist/`. The platform commands above create installable development builds.

For device testing, try the following on an iPhone and a mid-range Android phone.

1. Open **Levels → Easy → Garden anemones**. Use a wide Ink brush with Lines on. Draw from the middle of a flower across a petal. Only the middle should change. Lift, start in the petal, then repeat with Lines off. Check undo, redo and erasing. Repeat on a **Hard** page such as **Bakery Nap**.
2. Try each brush, vary pressure on a compatible pen and hold a fingertip still. Check width changes and compare with Pressure off. Toggle haptics in Settings and check both states on hardware that supports vibration.
3. Pinch and rotate the paper behind the controls. Change color and draw again. Check that the mark lands under your finger and that opening the wheel preserves your view. Turn the phone sideways and repeat.
4. Pan at the initial zoom and check Fit appears. Open Brush, select Ink, use Adjust and close it. Hide and restore the tools. Verify the paper stays put throughout, then use Fit. Check that a pinch leaves no dot, a two-finger tap restores the tools and Android Back dismisses a tray or exits full screen before leaving the page.
5. Mark a drawing finished in Studio. Relaunch the app, check that your page and preferences survived, then edit it again. Check contrast, safe areas, larger text and screen reader labels in both appearances. On iOS, check the controls with Reduce Transparency enabled.
