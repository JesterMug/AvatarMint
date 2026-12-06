# Avatar Mint

Profile pictures generated from any text. Twelve formulas, eight palettes, PNG export up to 2048 px. macOS 27.

## Build

```bash
~/Applications/xcodegen-dl/xcodegen/bin/xcodegen generate
xcodebuild -scheme AvatarMint -configuration Release -destination 'platform=macOS' -derivedDataPath build/dd build
```

## Release

`scripts/release.sh` builds a Developer ID signed, notarised app and DMG. `scripts/release.sh --layout-only` builds the DMG without signing for distribution.
