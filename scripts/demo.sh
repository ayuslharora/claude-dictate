#!/bin/sh
# Films the README's pictures into docs/. Needs ffmpeg. Opens a window at the bottom of the screen for 15 seconds.
set -e
cd "$(dirname "$0")/.."
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$work/message" "$work/close" docs
swiftc -o "$work/demo" scripts/demo/main.swift Sources/Indicator.swift Sources/Lens.swift Sources/Romanise.swift
"$work/demo" "$work/message" message
"$work/demo" "$work/close" close
gif() {  # file, frames, width, first frame, how many
  ffmpeg -v error -y -framerate 20 -start_number "$4" -i "$work/$2/%04d.png" -frames:v "$5" \
    -filter_complex "scale=$3:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=200:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" "docs/$1"
}
gif demo.gif message 1280 0 999
gif listening.gif close 380 14 44
gif finishing.gif close 380 66 38     # two rounds of the dots
[ -z "$KEEP" ] || cp -R "$work/message" "$work/close" "$KEEP"
ls -l docs
