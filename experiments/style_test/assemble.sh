#!/bin/sh
# Puts the style test together with the game's own scripts in build/style_test. Usage: assemble.sh
# Run fetch_assets.py and make_textures.py first.
set -e
cd "$(dirname "$0")/../.."
out=build/style_test
mkdir -p "$out/assets"
rm -rf "$out/scripts" "$out/data"
cp -r scripts data "$out/"
rm "$out/scripts/world/mesh_kit.gd" "$out/scripts/world/mesh_kit.gd.uid"
cp -ru experiments/style_test/assets/. "$out/assets/"
rm -rf "$out/assets/sky_full"
cp experiments/style_test/*.gd experiments/style_test/*.gdshader experiments/style_test/*.tscn experiments/style_test/project.godot experiments/style_test/export_presets.cfg "$out/"
echo "$out"
