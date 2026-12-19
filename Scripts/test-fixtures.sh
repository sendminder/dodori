#!/bin/bash
# Synthetic, test-only media. The release build has no FFmpeg dependency.
set -euo pipefail
cd "$(dirname "$0")/.."
folder=".build/AudioFixtures"
mkdir -p "$folder"
command -v ffmpeg >/dev/null || { echo "Skipping optional format fixtures (ffmpeg unavailable)"; exit 0; }
for extension in mp3 m4a flac wav aiff; do
    options=()
    if [[ "$extension" = mp3 ]]; then
        options=(-i Dodori/Resources/Moon.png -map 0:a -map 1:v -c:v copy -disposition:v:0 attached_pic -id3v2_version 3)
    fi
    ffmpeg -hide_banner -loglevel error -f lavfi \
        -i 'aevalsrc=0.13*sin(2*PI*250*t)*(0.6+0.4*abs(sin(2*PI*t/3)))|0.17*sin(2*PI*375*t):d=3.2:s=44100' \
        ${options[@]+"${options[@]}"} \
        -metadata title="달빛" -metadata artist="Dodori" -metadata album="Midnight" -y "$folder/Test.$extension"
done
