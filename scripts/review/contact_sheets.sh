#!/usr/bin/env bash
# Builds one contact sheet per run clip so Claude can review naturalness from still frames.
# Each GIF is side-by-side (left: approved model, right: new model); the sheet stacks N evenly spaced frames
# in a grid, upscaled so posture, feet and arms are readable.
# Usage: scripts/review/contact_sheets.sh RUN_ID OUT_DIR   (GIFs from the `media` branch)
set -euo pipefail
RUN_ID="$1"; OUT="$2"; FRAMES="${FRAMES:-12}"
REPO="$(cd "$(dirname "$0")/../.." && pwd)"; cd "$REPO"
git fetch -q origin media
SRC="$OUT/gif"; mkdir -p "$SRC" "$OUT/sheets"
git archive origin/media "runs/$RUN_ID" | tar -x -C "$SRC"
for g in "$SRC/runs/$RUN_ID"/*.gif; do
  name="$(basename "$g" .gif)"
  n=$(ffprobe -v error -count_frames -select_streams v:0 -show_entries stream=nb_read_frames -of csv=p=0 "$g")
  step=$(( n / FRAMES > 0 ? n / FRAMES : 1 ))
  ffmpeg -v error -y -i "$g" -vf "select='not(mod(n\,$step))',scale=iw*2:ih*2:flags=lanczos,tile=3x$(( (FRAMES + 2) / 3 )):padding=4:color=white" \
    -frames:v 1 "$OUT/sheets/$name.png"
done
echo "sheets: $(find "$OUT/sheets" -name "*.png" | wc -l)"
