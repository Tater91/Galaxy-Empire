#!/bin/sh
# Puts the look test together with the game's own scripts in build/look_test. Usage: assemble.sh
set -e
cd "$(dirname "$0")/../.."
out=build/look_test
mkdir -p "$out"
rm -rf "$out/scripts" "$out/data" "$out/models"
cp -r scripts data "$out/"
cp -r experiments/look_test/models "$out/"
cp experiments/look_test/*.gd experiments/look_test/*.gdshader experiments/look_test/*.tscn experiments/look_test/project.godot experiments/look_test/export_presets.cfg "$out/"
echo "$out"
