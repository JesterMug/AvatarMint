# Avatar Mint

Avatar Mint turns any piece of text into a profile picture. You type a name, a word or anything else, pick one of 26 drawing formulas and a palette, and export a square PNG. The same text with the same settings always gives the same picture, so you can make it again later, on another Mac or in a browser.

It comes as a Mac app and as a web page. Both have the same formulas, palettes and options.

<p align="center"><a href="https://jestermug.github.io/AvatarMint/"><img src="docs/open-in-browser.svg" alt="Open Avatar Mint in your browser" width="420"></a></p>

![The main window, with the Phyllotaxis formula and the "From seed" palette](docs/main-window.png)

![The Lorenz attractor with the Night palette](docs/lorenz-night.png)

All 26 formulas for the text `orbit-7q2k` with the "From seed" palette at complexity 55, rendered with the command-line tool described below:

![Contact sheet of all 26 formulas](docs/all-styles.png)

## How it works

The text is hashed with a cyrb53-style 32-bit hash, and that number seeds a mulberry32 random number generator. Each formula salts the text with its own short id (`phyl`, `clif`, `julia` and so on), so changing the formula gives a different stream of numbers, but the same text and formula always give the same stream. The palette uses its own salt (`pal`).

Every formula is real maths. The app draws with Core Graphics and the web page with an HTML canvas, from the same code ported line for line, and the caption under the preview shows the formula with the numbers your text produced. For example, `orbit-7q2k` gives `θₙ = n·137.654°, rₙ = c√n, 1213 seeds, arms coloured mod 13` for Phyllotaxis.

Complexity (0 to 100) changes how much each formula draws. A few examples from the code:

- Phyllotaxis: 250 seeds at 0, up to 2000 at 100.
- Julia set: 50 iterations at 0, up to 250 at 100.
- Voronoi: 6 cells at 0, up to 50 at 100.
- Truchet tiles: a 3 by 3 grid at 0, up to 14 by 14.
- Identicon: a 5, 7, 9 or 11 cell grid, mirrored down the middle.
- Harmonograph: 6000 to 30000 points.

The formulas fall into two groups. Shapes (spirals, curves, attractors, packed circles) are drawn on a plain background. Patterns (tilings, fractals, fields) fill the whole square. When "Fit to circle" is on, which is the default, shapes are rescaled so every mark sits within 0.46 of the image size from the centre, which keeps them inside a circular crop with a small margin. Fitting only rescales the drawing. It never changes the order of the random draws, so you get the same picture either way, just smaller or larger. Patterns are not fitted because they are meant to run off the edges.

The Strange attractor feeds each point back through sine and cosine thousands of times, so a difference in the last bit between two maths libraries would grow into a different picture. It uses its own sine and cosine, built from plain multiplication and addition, which give the same bits everywhere. The Mandelbrot zoom and the Electron orbital use them for their view rotation for the same reason.

Rendering runs in the background, on separate threads in the app and in web workers on the page. The preview is drawn at 1024 pixels and the export at whatever size you pick. Most formulas take a few milliseconds. Reaction-diffusion and Crystal growth are the slow ones.

## The formulas

| Formula | What it draws | Kind |
| --- | --- | --- |
| Phyllotaxis | Sunflower seed spiral | Shape |
| Strange attractor | Clifford map | Shape |
| Julia set | z → z² + c | Pattern |
| Spirograph | Hypotrochoid | Shape |
| Harmonograph | Damped pendulums | Shape |
| Flow field | Particles on noise | Pattern |
| Voronoi | Nearest-seed cells | Pattern |
| Maurer rose | Rose curve chords | Shape |
| Truchet tiles | Coin-flip arcs | Pattern |
| Identicon | Mirrored pixel grid | Shape |
| Superformula | Gielis shapes | Shape |
| Interference | Overlapping ripples | Pattern |
| Mandelbrot zoom | Deep zoom on the edge | Pattern |
| Lorenz attractor | Chaotic convection | Shape |
| Penrose tiling | Aperiodic rhombi | Pattern |
| Apollonian gasket | Circles in circles | Shape |
| Cellular automaton | Elementary rules | Pattern |
| Chladni figure | Vibrating plate | Pattern |
| Dragon curve | Folded paper fractal | Shape |
| Reaction-diffusion | Turing patterns | Pattern |
| Field lines | Magnetic poles | Pattern |
| Electron orbital | Hydrogen wavefunction | Shape |
| Crystal growth | Diffusion-limited aggregation | Shape |
| Circle packing | Largest-fit circles | Shape |
| Isometric blocks | Mirrored height map | Shape |
| Constellation | Spanning-tree stars | Shape |

## Features

- 8 palettes: From seed, Riso, Ink, Night, Ember, Moss, Candy and Mono. Each is a background plus four colours. "From seed" picks a hue from your text and goes dark about 55% of the time.
- Complexity slider from 0 to 100 (default 55).
- Scale slider from 40% to 150% in steps of 5. Above 100% the drawing is cropped at the edges and "Fit to circle" no longer holds.
- Circle preview, which shows the picture the way a site that crops avatars to a circle would show it. It only affects the preview, not the exported file.
- Export as PNG at 512, 1024 or 2048 pixels square. Files are named `avatar-<text>-<formula id>.png`.
- Copy the image to the clipboard, drag the preview into another app, or use the Share button.
- Shuffle makes up a random seed like `comet-r81p`.
- Your last text and settings are kept between launches.
- In the Mac app the menus have keyboard shortcuts: ⌘S export, ⇧⌘C copy, ⌘R shuffle, ⌘K circle preview, ⌘1 to ⌘9 for the first nine formulas.

The Mac app is sandboxed, only writes files where you choose to save them, and makes no network calls. The web page draws everything in your browser and sends nothing anywhere.

## Requirements

- For the Mac app, macOS 27 or later. The web page works in any current browser.
- Xcode 27 to build it (tested with 27.2). Swift 6 with strict concurrency, and warnings are treated as errors.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) 2.49.0, but only if you change `project.yml`. The generated `AvatarMint.xcodeproj` is committed.

No third-party packages.

## Building and running

```bash
xcodebuild -scheme AvatarMint -configuration Release -destination 'platform=macOS' -derivedDataPath build/dd build
open build/dd/Build/Products/Release/AvatarMint.app
```

The project signs with the team set in `Config/Shared.xcconfig`. If you don't have that team, either put your own `DEVELOPMENT_TEAM` there or sign ad hoc for a local build:

```bash
xcodebuild -scheme AvatarMint -configuration Release -destination 'platform=macOS' -derivedDataPath build/dd CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build
```

Or open `AvatarMint.xcodeproj` in Xcode and press Run.

If you edit `project.yml`, regenerate the project with `xcodegen generate` rather than editing the `.xcodeproj` by hand.

The web page needs no build. Open `web/index.html` in a browser, or use the hosted copy at [jestermug.github.io/AvatarMint](https://jestermug.github.io/AvatarMint/). Every push to `main` that changes `web/` publishes it to GitHub Pages through `.github/workflows/pages.yml`.

## Making a release

```bash
scripts/release.sh
```

This produces `build/release/AvatarMint-<version>.dmg`, signed with Developer ID and notarised. In order, it:

1. Regenerates the project with XcodeGen and archives a Release build. The build number is the current date and time.
2. Exports the app with Developer ID signing and checks the signature.
3. Sends the app to Apple's notary service and staples the ticket.
4. Builds the DMG: a background drawn by `scripts/dmg-background.swift` at 1x and 2x (660 by 400 points, with a faint golden-angle spiral), the app and an Applications link side by side at 128 pixel icon size, and the app icon as the volume icon.
5. Notarises and staples the DMG, then checks both with `spctl`.
6. Runs `scripts/clean-builds.sh`.

Earlier DMGs in `build/release` are kept. The version comes from `MARKETING_VERSION` in `Config/Shared.xcconfig`, currently 1.1.0.

Signing and notarising use an App Store Connect API key. The script reads `ASC_KEY_ID` (and `ASC_ISSUER_ID` for a team key) from `~/.appstoreconnect/avatarmint.env`, and the key itself from `~/.appstoreconnect/private_keys/AuthKey_<id>.p8` or `ApiKey_<id>.p8`.

To check the DMG window layout without signing or notarising anything:

```bash
scripts/release.sh --layout-only
```

`scripts/clean-builds.sh` quits any test copy of the app that is running, removes test copies from Launch Services, deletes the project's DerivedData folders and scratch output in `build/`, and moves Xcode's archives of the app to the Trash. It keeps the DMGs, a zip of the crash symbols in `build/symbols`, and anything in `/Applications`.

## Tests

There is no XCTest target. The drawing code in `App/Render/` has no SwiftUI in it, so it is tested with a small command-line tool, `Tools/main.swift`, built straight from the same source files:

```bash
swiftc -O -swift-version 6 App/Render/*.swift Tools/main.swift -o build/make-icon
```

Check that no shape formula draws outside the circle. This renders every formula for 40 seeds at complexity 0, 55 and 100 (3120 images at 256 pixels) and reports how much of each drawing lands outside the circle. Every shape must report 0. Patterns spill on purpose. It takes about 40 seconds.

```bash
build/make-icon --check fit
```

Render every formula into one contact sheet and print each one's render time and formula. The image near the top of this page was made this way.

```bash
build/make-icon --sheet sheet.png orbit-7q2k auto 55 200
```

Render a single image:

```bash
build/make-icon out.png phyl auto 55 any-text 1024
```

The arguments are the output file, the formula id, the palette id, the complexity, the text, and optionally the size and `fit` or `nofit`.

## Project layout

```
App/
  AvatarMintApp.swift     window, menus and keyboard shortcuts
  ContentView.swift       sidebar of formulas, preview, controls
  Studio.swift            app state, rendering tasks, export and copy
  Render/
    Seed.swift            hash and random number generator
    Palette.swift         the 8 palettes
    Style.swift           the first 12 formulas
    MoreStyles.swift      the other 14 formulas
    Renderer.swift        sets up the bitmap, applies scale, encodes PNG
Tools/main.swift          command-line renderer and circle check
web/index.html            the web page: every formula, palette and option in one file
.github/workflows/        the Pages deploy
scripts/                  release.sh, clean-builds.sh, dmg-background.swift
Config/                   xcconfig files with the bundle id, team and version
project.yml               XcodeGen spec
```

## Credits

- The hash is based on bryc's cyrb53, and the random number generator is Tommy Ettinger's mulberry32. The web page uses the same two functions.
- The web page loads Hanken Grotesk and JetBrains Mono from Google Fonts. Both are under the SIL Open Font License 1.1. The Mac app bundles no fonts and uses the system font.
- The formulas themselves come from well-known maths: Vogel's sunflower model, Clifford Pickover's attractor, Johan Gielis's superformula, Peter Maurer's roses, Sébastien Truchet's tiles, Edward Lorenz's convection model, Penrose tilings, Ernst Chladni's plates, the Gray-Scott reaction-diffusion model and diffusion-limited aggregation.
