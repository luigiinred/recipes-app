#!/bin/bash
# Renders iphone.mp4. Needs `npm install` and `music/fetch.sh` here, plus ffmpeg and Google Chrome.
set -euo pipefail
cd "$(dirname "$0")"
D=../design
rm -rf assets renders; mkdir -p assets renders
cp $D/fonts/*.ttf $D/templates/shapes.js $D/screens/iphone/library.jpg ../../ScreenshotData/photos/caprese.jpg footage/* assets/
cp -R $D/logos $D/icons assets/
# The excerpt starts on a downbeat, so its bars line up with the scene changes.
ffmpeg -v error -y -ss 23.7614 -t 26.4 -i music/still-pickin-kevin-macleod.mp3 \
  -af "afade=t=in:d=0.03,afade=t=out:st=25:d=1.4,loudnorm=I=-16:TP=-1.5:LRA=7" -ar 48000 -ac 2 assets/music.wav
node build.mjs
npx hyperframes lint .
npx hyperframes render . -o renders/iphone.mp4 -f 30 -q delivery --video-bitrate 11M --video-frame-format png "$@"
# App Store Connect takes H.264 High at level 4.0 with 256 kbps stereo AAC.
ffmpeg -v error -y -i renders/iphone.mp4 -i assets/music.wav -map 0:v -map 1:a -t 26.4 -r 30 -c:v libx264 -preset slow -profile:v high -level 4.0 \
  -b:v 11M -maxrate 12M -bufsize 20M -pix_fmt yuv420p -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:a aac -b:a 256k -ar 48000 -movflags +faststart iphone.mp4
