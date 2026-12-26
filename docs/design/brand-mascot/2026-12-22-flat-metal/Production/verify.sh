#!/bin/zsh
set -euo pipefail
here="${0:A:h}"
root="${here:h:h:h:h:h}"
sourceDir="$root/Together/Features/BrandMascot"
out=${1:?Pass an output directory outside the app target}
mkdir -p "$out"
xcrun -sdk macosx metal -Wall -c "$sourceDir/Metal/Mascot.metal" -o "$out/production.air"
xcrun -sdk macosx metallib "$out/production.air" -o "$out/production.metallib"
for tool in Check Artwork; do
    xcrun -sdk macosx swiftc -swift-version 6 -O "$sourceDir"/Mascot{BehaviorState,Motion,ConfirmationMotion}.swift \
        "$sourceDir/Metal/MascotPainter.swift" "$sourceDir"/Theatre/Mascot{Programme,Touch}.swift \
        "$here"/Render.swift "$here/$tool.swift" -o "$out/$tool"
done
"$out/Check" "$out/production.metallib" "${@:2}"
"$out/Artwork" "$out/production.metallib" "$out/ArtworkAssets"
