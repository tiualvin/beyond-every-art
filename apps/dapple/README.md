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

- **Library** has 12 drawings. On first use, tap **Start an easy drawing** for four Easy pages. **Levels** also includes Medium and Hard. Search within a level and use **‹ Library** to return to categories. Hold a page for its options.
- **Continue** names the last unfinished drawing you edited. After a mark, **Saved on this device** confirms that Dapple stored the change. If a save fails, tap the error to retry. The example colors alone do not count as progress.
- **Favorites** lets you pin, remove, sort and filter drawings. **Studio** groups saved drawings by progress or collection. Use the three-dot menu to mark a page finished. Drawing on it again moves it back to In progress.
- **Paper** lets you move, pinch and twist the page with two fingers. Select **Move** to drag with one finger. Tap Move again or hold it to center, straighten, zoom or rotate. **Fixed** keeps the page still.
- **Fit** centers and straightens the page, then hides the controls. Zooming in also puts a Fit shortcut near Move. Keep drawing with one finger or a pen. **Tap once with two fingers** to bring the tools back. Android Back and the screen reader action **Show tools** also work. Turn off Gesture tips in Settings to skip the brief reminder.
- **Brush** previews Pencil, Ink, Marker, Pastel and Wash in the current color. Each remembers its own size and opacity. Drag the size slider or tap **−** and **+** for one-point steps. Reset restores the selected brush. Use a pressure-sensitive stylus, or let your finger linger to make a wider mark. On screens without a force sensor, Dapple uses contact size when available, stroke speed and pauses. Switch **Pressure** off for a fixed width.
- **Stay in lines** on the desk and **Stay inside the lines** in Brushes share one setting for brushes and erasers. With it on, start inside a shape, draw across its edge and lift before starting another shape. A stroke starting directly on a printed line is ignored. The setting starts off and follows you between drawings. Changing it leaves existing marks alone.
- **Color** opens the wheel, hue, saturation and brightness sliders, palettes and recent colors. The sheet fits a preview of the whole page above it in portrait or beside it in landscape. Tap the preview or Done to restore the previous view and draw. Erase removes color while preserving the printed linework.
- **Settings** is the only place to choose Light, Dark or System appearance. It also controls default paper mode, gesture tips, haptic feedback and the starting palette. On supported devices a light tap marks the start of a stroke and a second pulse signals a firm press.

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

For device testing, try these checks on an iPhone and a mid-range Android phone. Repeat in landscape, in dark mode and with larger text. Check the side rails and the color wheel on iPad.

1. On first use, open **Start an easy drawing → Garden anemones**. Make a mark and check the save confirmation. Return to Easy, then use **‹ Library**. Edit **Bakery Nap**. Relaunch, check that **Continue Bakery Nap** clears the tabs and opens the right page, and verify both drawings in Studio.
2. Identify the line setting before drawing. Turn it on in Brushes, check the desk switch, and draw from the middle of a flower across a petal. Only the middle should change. Repeat with the switch off. Check undo, redo and erasing. Verify that VoiceOver and TalkBack report the switch name and state.
3. Find all five stroke samples. Select Pastel, step away from 26 pt and back, draw and undo. Switch brushes and check that each keeps its settings. Compare Pressure on and off with a pen and a fingertip. Check haptics on supported hardware.
4. Pinch and rotate the paper. Choose a color and check that the wheel preserves your view. Use the nearby Fit shortcut. Verify a pinch leaves no dot and a two-finger tap restores the tools. Repeat Fit in Fixed mode. On Android, Back should dismiss the wheel or exit Fit before leaving the drawing.
5. Mark a drawing finished in Studio. Relaunch and check its state and preferences, then edit it again. Check contrast and safe areas. On iOS, check the controls with Reduce Transparency enabled.
