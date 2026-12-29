#!/bin/bash
# Cuts raw/ into footage/. Each part is start:end:speed in seconds of the recording; hold:<seconds> freezes the first frame.
# The times belong to the recordings behind the current footage: set them again after recording.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p footage

cut() {
  local scene=$1 name=$2 hold=0 filters="" labels="" n=0; shift 2
  # Simulator recordings skip still frames, so they need a constant rate before anything is timed.
  ffmpeg -v error -y -i "raw/$scene.mov" -vf "fps=30,scale=676:1470:flags=lanczos" -an -c:v libx264 -crf 6 -preset ultrafast -g 30 -pix_fmt yuv420p "raw/$scene-30.mp4"
  for part in "$@"; do
    if [[ $part == hold:* ]]; then hold=${part#hold:}; continue; fi
    IFS=: read -r from to speed <<<"$part"
    filters+="[0:v]trim=$from:$to,setpts=(PTS-STARTPTS)/$speed[p$n];" labels+="[p$n]" n=$((n + 1))
  done
  ffmpeg -v error -y -i "raw/$scene-30.mp4" -filter_complex "$filters${labels}concat=n=$n,fps=30,tpad=start_duration=$hold:start_mode=clone:stop_duration=1:stop_mode=clone[v]" \
    -map "[v]" -an -c:v libx264 -crf 17 -preset slow -g 15 -pix_fmt yuv420p -movflags +faststart "footage/$name.mp4"
}

cut Hero hero 21.6:25.6:1
cut Cook cook 25.2:27.2:1 27.2:30.8:2.7 30.8:33.4:1
cut Plan plan 15.6:17.5:1.9 22.9:28.05:6 28.05:30.6:1
cut Shop shop hold:0.8 16.25:21.8:1.45
