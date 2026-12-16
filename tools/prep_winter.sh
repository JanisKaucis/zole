#!/bin/sh
# Cuts the generated winter art (assets/themes/winter) into game-ready PNGs
# in assets/themes/winter/cut. Run from the project folder: sh tools/prep_winter.sh
G="${GODOT:-$HOME/Godot/Godot_v4.7.2-stable_win64_console.exe}"
SRC="$(pwd)/assets/themes/winter"
OUT="$SRC/cut"
mkdir -p "$OUT"
run() { "$G" --headless --path . -s res://tools/prep_art.gd -- "$@" 2>&1 | grep -E "saved|ERROR"; }
run "$SRC/background.jpg" "$OUT/background.png" cover 1920 1080
run "$SRC/cabin_b.jpg" "$OUT/cottage.png" flood 0.06 512
run "$SRC/crystal_ball.jpg" "$OUT/crystal_ball.png" flood 0.05 512
run "$SRC/pine.jpg" "$OUT/pine.png" ellipse 0.5 0.52 0.2 0.42 0.35 400
run "$SRC/pond.jpg" "$OUT/pond.png" ellipse 0.5 0.5 0.3 0.48 0.25 512
run "$SRC/snowman.jpg" "$OUT/snowman.png" ellipse 0.5 0.47 0.36 0.53 0.3 400
run "$SRC/card_back.jpg" "$(pwd)/assets/cards/ember_back.png" card 300 424 26
run "$SRC/snowman_body.jpg" "$OUT/snowman_body.png" flood 0.035 400
run "$SRC/snowman_hat.jpg" "$OUT/snowman_hat.png" flood 0.035 256
run "$SRC/crystal_stand_b.jpg" "$OUT/crystal_stand.png" flood 0.035 400
run "$SRC/snowman_bald.jpg" "$OUT/snowman_bald.png" flood 0.035 400 0.025
