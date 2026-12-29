# Gleam artwork and provenance

Gleam is a coloring book from Beyond Every Art. The original Dapple designs supply the illustrations. The [original credits](https://github.com/tiualvin/beyond-every-art/blob/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple/README.md) and [catalog](https://github.com/tiualvin/beyond-every-art/blob/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple/src/artwork.ts) identify no individual illustrator. Confirm the original illustration and icon rights and the working name before distribution. This internal build grants no new license.

## Artwork in the book

| Collection or origin | Drawings                                                                                 |
| -------------------- | ---------------------------------------------------------------------------------------- |
| Little Companions    | Bakery Nap and Pond Pals                                                                 |
| Small Rituals        | Bread Day                                                                                |
| The Artist’s Table   | Window Seat                                                                              |
| In Bloom             | Flower Shop                                                                              |
| After Hours          | Moonlit Story                                                                            |
| Original line art    | Garden anemones, Hillside cottages, Olive grove, Tea for two, Luna moth and Coastal walk |
| Daily unlocks        | Moonrise Cove and Daybreak Peaks                                                         |
| Premium prints       | Star Garden and Above the Clouds                                                         |

Window Seat and Moonlit Story use covers reconstructed from the original design references. The full credit for Bakery Nap remains Little Companions, from Beyond Every Art. Its tabby sleeps in the window above a bakery counter.

## Source files

- The owner supplied the 1254 × 1254 painted G for Gleam. The app icon and in-app mark are opaque sRGB exports of that image at 1024 and 192 pixels. The recording supplied for design review contributes no assets to the app.
- [Dapple #270](https://github.com/tiualvin/beyond-every-art/tree/c649472ebe9d15ceacfa9dddd2831807242cb22e/apps/dapple) at `c649472ebe9d15ceacfa9dddd2831807242cb22e` supplied the six illustrated JPEGs, twelve original JSON guides, four illustrated tab icons, three appearance previews, drawing paths, metadata, palettes, brush defaults, pressure response and ink separation. The copied files match the original Git blobs.
- [Moonrise Cove paths](https://github.com/tiualvin/beyond-every-art/blob/cc49b69c58b6bbed3d8d7da7608e852f6a96a539/apps/dapple/src/bonusArtwork.ts) and its [guide](https://github.com/tiualvin/beyond-every-art/blob/cc49b69c58b6bbed3d8d7da7608e852f6a96a539/apps/dapple/assets/regions/moonrise-cove.json) came from the earlier design reference at `cc49b69c58b6bbed3d8d7da7608e852f6a96a539`. Only the artwork data was reused. The native test implements the simulated reward interactions in Swift.
- Daybreak Peaks, Star Garden and Above the Clouds are original, AI-assisted vector drawings for the internal Gleam build. Each drawing uses closed paths in front-to-back order for both the printed outlines and the coloring boundaries. The Lake references supplied no artwork, text or code.
- [Artwork metadata](Scripts/artwork.json) retains the source vector paths. [The offline compiler](Scripts/bake-regions.mjs) uses CanvasKit 0.41.0 to create ten transparent print layers and sixteen compact guide rasters at three pixels per paper point. The generated files ship in the project. CanvasKit, Expo and JavaScript are absent from the app runtime.
- [SHA-256 manifest](Scripts/Artwork.sha256) records the copied and generated assets. From the project directory run `shasum -a 256 -c Scripts/Artwork.sha256`. For artwork maintenance, use the reproduction command in [VERIFY.md](VERIFY.md).

Bakery Nap’s native guide revision `apple-1` splits the right doughnut’s hole from the icing at load time. It relabels 598 pixels in region 170 as region 215 for clipping and keeps the original print intact. This adjustment applies only to Bakery Nap. Each native save carries its own page identifier and guide revision.
