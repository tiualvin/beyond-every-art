# Artwork and provenance

**Bakery Nap** belongs to the Little Companions collection in Dapple, a coloring book from Beyond Every Art. A tabby sleeps in the window above a bakery counter.

The image and launcher icon are the assets supplied for the Dapple designs. The [source README](https://github.com/tiualvin/beyond-every-art/blob/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple/README.md) and [artwork catalog](https://github.com/tiualvin/beyond-every-art/blob/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple/src/artwork.ts) do not identify an individual illustrator. Retain these credits and confirm the original illustration, icon rights and working name before any distribution. This internal comparison gives no new license.

The following files are unchanged from `apps/dapple` at `c649472ebe9d15ceacfa9dddd2831807242cb22e`.

| Original resource                | SHA-256                                                            |
| -------------------------------- | ------------------------------------------------------------------ |
| `assets/pages/bakery-nap.jpg`    | `5d01de40371ead5d161048da8f76b2b25e66510aae77dd7ee579d93677215328` |
| `assets/regions/bakery-nap.json` | `a50a1e0586207046ffcedd6c96d179640de323ae331c7515fc2fed8be5d6d1aa` |
| `assets/icon.png`                | `637c397ed4509c347aa6e9b84540c9446a8d6556086b6a54b752bbbe1eb61c60` |

The native app reuses the three palettes, pressure response, paper dimensions, ink isolation and brush defaults from the same revision. The guide generator samples the 214 original paths with the same CanvasKit version used in the baseline tests. It produces a compact local file for the native engine. The app has no Skia, Expo, JavaScript, third-party font or icon dependency.

The Apple guide revision `apple-1` splits the right doughnut’s hole from the icing at load time. It relabels 598 pixels in region 170 as region 215 for clipping and leaves the printed linework intact. The save format records this revision so replay cannot silently use a different boundary.
