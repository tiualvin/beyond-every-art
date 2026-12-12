# Dapple native pilot

Dapple is a standalone Expo app for iPhone, iPad, and Android. This pilot brings the approved [Library and Paper mockup](reference/library-paper.html) into React Native and Skia. The archived HTML stays available as a visual and interaction reference.

The Library has six bundled drawings. Choose a page, use the Color wheel, and draw. Studio shows work saved on the device. Projects are stored separately by drawing, so opening another page keeps each drawing’s progress independent.

## Run on a phone

Use Node 24 and run these commands from `apps/dapple`:

```sh
npm ci
npm start
```

Open the QR code in Expo Go on the same network if it supports this project’s Expo SDK 58. For a local native build, use `npm run android` with an Android SDK and device or emulator, or `npm run ios -- --device` on a Mac with Xcode and a configured Apple development team. `npm run ios` opens the iOS Simulator.

The package is independent of the website’s pnpm install and deployment. The `preview` EAS profile is configured for internal distribution when an Expo project and platform signing are set up.

## First device test

1. Open Garden anemones in the Library and make a few marks.
2. In Paper mode, use two fingers to drag, turn, and zoom the sheet. Touch and draw again after rotating. The marks should follow the paper and land where your finger touches.
3. Tap Move to position the paper with one finger. Tap Fit to recenter it. Try Fixed to keep it in place.
4. Use Undo and Redo, then return to Studio. Close the app, reopen it, and resume the same drawing.

Repeat on an iPhone and a mid-range Android phone. An iPad is useful for checking how the canvas behaves at larger sizes.

## Verify source and bundles

```sh
npm run typecheck
npm test
npm run export:native
```

The export command creates the JavaScript bundles in `dist/`. The platform commands above create installable development builds.
