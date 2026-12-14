# Dapple

Dapple is a standalone Expo and React Native coloring app for iPhone, iPad and Android. It uses Skia for the paper, brush strokes and color wheel. The website and its pnpm install, CMS and deployment run independently.

## Run on a phone

Use Node 24. From `apps/dapple` run

```sh
npm ci
npm start
```

Open the QR code in Expo Go on the same network if your installed version supports Expo SDK 58. For a local development build use `npm run android` with an Android SDK and emulator or connected device. On a Mac with Xcode, `npm run ios` opens the simulator. Use `npm run ios -- --device` with a configured Apple development team for a connected iPhone.

The `preview` EAS profile supports internal distribution once an Expo project and signing are configured.

## What to try

- **Library** has 12 drawings. Search by name, subject or collection. Hold a drawing for page options. The featured page resumes your most recently edited unfinished drawing.
- **Favorites** lets you pin, remove, sort and filter drawings. **Studio** groups saved drawings by progress or collection. Use the three-dot menu to mark a page finished. Drawing on it again moves it back to In progress.
- **Paper** lets you move, pinch and twist the page with two fingers. Select **Move** to drag with one finger. Tap Move again or hold it for precise zoom and rotation. **Fit** centers and straightens the paper. **Fixed** keeps the page still.
- **Color** opens the wheel, hue, saturation and brightness sliders, palettes and recent colors. The sheet fits a preview of the whole page above it in portrait or beside it in landscape. Tap the preview or Done to restore the previous view and draw. Erase removes color while preserving the printed linework.
- **Settings** controls Light, Dark or System appearance, default paper mode, gesture tips, haptic feedback and the starting palette.

## Artwork and local saves

Six illustrated pages join the six original line drawings. The app uses the supplied Dapple launcher icon and the illustrations, tab and tool icons and appearance previews from the iPhone and Android designs. The Window Seat and Moonlit Story covers and the paper backgrounds were reconstructed from the references. The [earlier Library and Paper prototype](reference/library-paper.html) is archived for comparison.

On a fresh install four starter pages and four favorites reproduce the examples in the designs. Choose **Hide starter colors** to start from the printed lines or **Show starter colors** to bring the example back. This changes only the underlying colors. Your brush and eraser strokes are kept separately. Moonlit Story shows an example cover and opens as line art.

Projects and preferences stay on this device in AsyncStorage. Existing pilot saves retain their drawing IDs and coordinates. Each page saves independently, including eraser strokes and completion status. There is no account or cloud backup. Removing the app can remove your work.

## Verify changes

```sh
npm run typecheck
npm test
npm run export:native
```

The export produces Android and iOS JavaScript bundles and assets in `dist/`. The platform commands above create installable development builds.

For device testing, try the following on an iPhone and a mid-range Android phone.

1. Find a drawing, add it to Favorites and open it. Draw, undo, redo and erase. Confirm that the printed lines are intact.
2. Pinch and rotate the paper, change color, then draw again. Check that the mark lands under your finger and that opening the wheel preserves your view. Turn the phone sideways and repeat.
3. Try Paper, Fixed and Fit, then toggle the gesture hints and haptics. Confirm that the Android back button dismisses the color sheet first.
4. Mark a drawing finished in Studio. Relaunch the app, check that your page and preferences survived, then edit it again.
5. Check contrast, safe areas, larger text and screen reader labels in both appearances. On iOS, check the frosted controls with Reduce Transparency enabled.
