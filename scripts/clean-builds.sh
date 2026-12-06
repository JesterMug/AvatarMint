#!/bin/zsh
# Clears away every build of Avatar Mint on this Mac except the ones you keep: a copy installed in
# /Applications, and the notarised DMG in build/release.
#
# Removed: running test copies (quit first), Launch Services' memory of them, the release archive
# (its crash symbols are kept, zipped, in build/symbols), Xcode's build folders for the project,
# Xcode's own archives of the app (moved to the Trash), and the scratch output in build/.
#
#   scripts/clean-builds.sh        # run by scripts/release.sh at the end of a release
set -uo pipefail
cd "$(dirname "$0")/.."

bundle="dev.avatarmint.app"
lsregister="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
freed_before=$(df -k . | awk 'NR==2 { print $4 }')

# Quit any copy that isn't the installed one.
for pid in $(pgrep -f 'AvatarMint\.app/Contents/MacOS/AvatarMint|Avatar Mint\.app/Contents/MacOS/AvatarMint'); do
  cmd=$(ps -o command= -p "$pid" 2>/dev/null)
  [[ "$cmd" == /Applications/* ]] || { kill "$pid" 2>/dev/null && echo "✓ quit a test copy"; }
done
sleep 1

# Launch Services remembers every copy it has seen and can open the wrong one: forget all but
# /Applications, while the copies are still on disk.
"$lsregister" -dump 2>/dev/null | sed -nE 's/^path: *(.*(AvatarMint|Avatar Mint)\.app) \(0x[0-9a-f]+\)$/\1/p' | sort -u | while read -r app; do
  [[ "$app" == /Applications/* ]] || "$lsregister" -u "$app" >/dev/null 2>&1
done

# Release archive: keep its crash symbols, drop the rest. The DMG stays.
archive=build/release/AvatarMint.xcarchive
if [[ -d "$archive/dSYMs" ]]; then
  version=$(/usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleShortVersionString" "$archive/Info.plist" 2>/dev/null || echo unknown)
  build=$(/usr/libexec/PlistBuddy -c "Print :ApplicationProperties:CFBundleVersion" "$archive/Info.plist" 2>/dev/null || echo unknown)
  mkdir -p build/symbols
  rm -f build/symbols/*.zip(N)
  (cd build/release && zip -qry "../symbols/AvatarMint-$version-$build.zip" AvatarMint.xcarchive/dSYMs)
  echo "✓ kept crash symbols for $version ($build) in build/symbols"
fi
if [[ -d build/release ]]; then
  for item in build/release/*(N) build/release/.*(N); do
    [[ "$item" == */AvatarMint-*.dmg ]] || rm -rf "$item"
  done
fi

# Xcode's own archives of the app: to the Trash, not deleted outright.
for a in "$HOME"/Library/Developer/Xcode/Archives/*/AvatarMint*.xcarchive(N); do
  mv "$a" "$HOME/.Trash/${a:t:r} $(date +%H%M%S).xcarchive" && echo "✓ moved to the Trash: ${a:t}"
done
rmdir "$HOME"/Library/Developer/Xcode/Archives/*(N/^F) 2>/dev/null

# Debug builds and scratch output.
rm -rf "$HOME"/Library/Developer/Xcode/DerivedData/AvatarMint-*(N)
rm -rf build/dd build/samples build/make-icon build/make-icon-dbg build/make-icon-dbg.dSYM build/icon-1024.png build/*.log(N)

# Drop Launch Services records of copies that no longer exist (deleted builds, unmounted DMGs).
"$lsregister" -gc >/dev/null 2>&1

freed_after=$(df -k . | awk 'NR==2 { print $4 }')
echo "Done. About $(( (freed_after - freed_before) / 1024 )) MB freed. Kept: $(ls build/release/AvatarMint-*.dmg(N) 2>/dev/null | tr '\n' ' ')/Applications was not touched."
