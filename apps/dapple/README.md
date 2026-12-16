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

- **Library** has 12 free drawings. On first use, tap **Start an easy drawing** for four Easy pages. **Levels** also includes Medium and Hard. Search within a level and use **‹ Library** to return to categories. Hold a page for its options.
- **Today’s Page** is free. Open the Library’s All tab to find it. The six original line drawings rotate at local midnight and work offline after the app and assets have loaded. The daily pick uses its regular project, so you can skip days and resume it in Studio. If it’s your last unfinished drawing, the cover doubles as Today’s Page.
- **Continue** names the last unfinished drawing you edited. After a mark, **Saved on this device** confirms that Dapple stored the change. If a save fails, tap the error to retry. The example colors alone do not count as progress.
- **Favorites** lets you pin, remove, sort and filter drawings. **Studio** groups saved drawings by progress or collection. Use the three-dot menu to mark a page finished. Drawing on it again moves it back to In progress.
- **Paper** lets you move, pinch and twist the page with two fingers. Select **Move** to drag with one finger. Tap Move again or hold it to center, straighten, zoom or rotate. **Fixed** keeps the page still.
- **Fit** centers and straightens the page, then hides the controls. In portrait, zooming in also adds a Fit shortcut. Keep drawing with one finger or a pen. **Tap once with two fingers** to bring the tools back. Android Back and the screen reader action **Show tools** also work. Turn off Gesture tips in Settings to skip the brief reminder.
- **Brush** previews Pencil, Ink, Marker, Pastel and Wash in the current color. Each remembers its own size and opacity. Drag the size slider or tap **−** and **+** for one-point steps. Reset restores the selected brush. Use a pressure-sensitive stylus, or let your finger linger to make a wider mark. On screens without a force sensor, Dapple uses contact size when available, stroke speed and pauses. Switch **Pressure** off for a fixed width.
- **Stay inside the lines** in Brushes controls brushes and erasers. The desk shortcut, where shown, changes the same setting. With it on, start inside a shape, draw across its edge and lift before starting another shape. A stroke starting directly on a printed line is ignored. The setting starts off and follows you between drawings. Changing it leaves existing marks alone.
- **Color** opens the wheel, hue, saturation and brightness sliders, palettes and recent colors. In portrait the sheet fits a temporary preview above it. In landscape the panel opens beside the initial page and keeps the current pan, rotation and zoom. Tap outside or choose Done to return to drawing. Erase removes color while preserving the printed linework.
- **Settings** offers System, Light, Dark and Pastel for free. The optional Dawn & Dusk theme pack is a cosmetic preview with no checkout. Appearance changes leave the paper and stored colors alone. It also controls default paper mode, gesture tips, haptic feedback and the starting palette. On supported devices a light tap marks the start of a stroke and a second pulse signals a firm press.

The paper moves behind the floating controls. Dapple uses native Liquid Glass on supported iOS 26 builds, native blur on other iOS versions and a blur target on Android 12 and newer. The Android editor samples the stationary desk so a stroke does not invalidate the blur. Reduce Motion skips the paper, tool panel and save animations. Older Android versions use a translucent surface. Reduce Transparency on iOS gives the controls a solid background.

## Landscape controls

- On a compact phone, **Brush** shows one row of five stroke samples. Tapping a sample selects it and closes the strip. **Brush → Adjust** opens size, opacity, Pressure and Stay inside the lines. **Brushes** returns to the strip. Tap **Close** or outside a panel to dismiss it.
- **Color** and **Undo** sit beside Brush. **More** contains Redo, Erase, Move, Fit, Paper/Fixed and Reset. Reset restores the selected brush’s size and opacity. Use **More → Move** a second time or hold Move for zoom, rotation and centering. Back remains separate.
- On wide iPad layouts, tap the brush or color on the right rail. Only one tool panel opens at a time. The initial fit leaves space for the largest panel. If you manually zoom or move under the controls, a panel may cover part of the paper. Close it to reveal the same view.

## Optional bonus test

The default launch has no ad offer. To try the isolated local simulation on a Mac, stop Metro and restart it from this directory with

```sh
EXPO_PUBLIC_DAPPLE_BONUS_TEST=1 npm start -- --go
```

1. Scroll to the end of **Library → All**. Tap **Moonrise Cove → Start test ad**. The mock offers explicit test outcomes. No network ad, ad SDK, tracking or payment runs.
2. Try **Skip**, **Simulate error**, dismissal, and sending the app to the background during the simulation. Each leaves the page locked. Try **Complete test ad** last. The app unlocks the page only after saving a local test receipt.
3. Draw a mark and return to Library. Stop Metro, restart with the normal command, and open the same project on the same device. The unlocked page and mark should remain. The receipt is independent of artwork and preferences. Use a separate test device or clean simulator for a fresh locked case to avoid deleting drawings.

## Artwork and local saves

Six illustrated pages join the six original line drawings. Moonrise Cove is a separate original bonus illustration with its own line guide. The app uses the supplied Dapple launcher icon and the illustrations and tab and tool icons from the iPhone and Android designs. The Window Seat and Moonlit Story covers and the paper backgrounds were reconstructed from the references. The [earlier Library and Paper prototype](reference/library-paper.html) is archived for comparison.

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

For device testing, try these checks on an iPhone and a mid-range Android phone. Repeat in landscape, in dark mode and with larger text. Check the side rail and color wheel on iPad.

1. On first use, open **Start an easy drawing → Garden anemones**. Make a mark and check the save confirmation. Return to Easy, then use **‹ Library**. Edit **Bakery Nap**. Relaunch, check that **Continue Bakery Nap** clears the tabs and opens the right page, and verify both drawings in Studio.
2. Identify the line setting before drawing. Turn it on in Brushes, check any visible desk shortcut, and draw from the middle of a flower across a petal. Only the middle should change. Repeat with the switch off. Check undo, redo and erasing. Verify that VoiceOver and TalkBack report the switch name and state.
3. Find all five stroke samples. Select Pastel, step away from 26 pt and back, draw and undo. Switch brushes and check that each keeps its settings. Compare Pressure on and off with a pen and a fingertip. Check haptics on supported hardware.
4. Pinch and rotate the paper. Choose a color and check that the wheel preserves your view. Use Fit from the header or More. Verify a pinch leaves no dot and a two-finger tap restores the tools. Repeat Fit in Fixed mode. On Android, Back should dismiss the wheel or exit Fit before leaving the drawing.
5. Mark a drawing finished in Studio. Relaunch and check its state and preferences, then edit it again. Check contrast and safe areas. On iOS, check the controls with Reduce Transparency enabled.
6. In the compact landscape editor, pinch, pan and turn the paper, then open Brush, Adjust, More and Color in turn. Check each dismissal and the first stroke after it. The view must stay put and a tool touch must never draw. Repeat in portrait and on the wide iPad canvas.
7. Switch appearance, including System, and reopen a saved drawing after relaunch. Change the OS appearance while System is selected. Compare the paper, a pressure stroke, an eraser mark and all saved colors. Enable Reduce Motion, then open a panel and save a stroke.
8. Once the bundle is loaded, disconnect from the network and make a mark on Today’s Page. Check the Library across local midnight and on returning from the background. Yesterday’s work should remain accessible from Studio. Test cold offline startup with an installed build, since Expo Go normally fetches its bundle from Metro.
