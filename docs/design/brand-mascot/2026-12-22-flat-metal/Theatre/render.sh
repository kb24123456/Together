#!/bin/zsh
# Run build.sh first. Keep generated frames, films and HTML outside the repo.
set -euo pipefail
cd "${0:a:h}"
out=${1:?Supply the absolute output directory used by build.sh}
work="$out/work"
lib="$out/OneTwo Theatre.app/Contents/Resources/show.metallib"
[[ -f "$lib" ]] || { echo 'Run ./build.sh first' >&2; exit 1; }
ffmpeg=$(command -v ffmpeg || python3 -c 'import imageio_ffmpeg as f; print(f.get_ffmpeg_exe())')
mkdir -p "$out/preview"
sources=(../Motion.swift ../Painter.swift ../Capture.swift Programme.swift)
swiftc -swift-version 6 -O "${sources[@]}" Print.swift -o "$work/film"
"$work/film" "$lib" "$work/day" 896 light
"$work/film" "$lib" "$work/night" 896 dark
"$work/film" "$lib" "$work/L" 768 left
"$work/film" "$lib" "$work/R" 768 right
python3 Score.py "$work/music.wav"
python3 Score.py "$work/duet.wav" duet
python3 Movies.py "$work" "$out/preview"
python3 -B Offline.py "$work" "$out/preview"
swiftc -swift-version 6 -O "${sources[@]}" Pet.swift TouchDemo.swift -o "$work/touch-demo"
"$work/touch-demo" "$lib" | "$ffmpeg" -v error -y -framerate 60 -f rawvideo -pix_fmt rgba \
  -s 896x1036 -i - -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" \
  -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -g 30 -crf 12 \
  -an -movflags +faststart "$out/preview/OneTwo-touch.mp4"
