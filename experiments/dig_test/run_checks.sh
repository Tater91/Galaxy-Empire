#!/bin/sh
# Runs every part of the dig test's checks. Timings come from the last ones, which run alone.
cd "$(dirname "$0")" || exit 1
godot --headless --path . --import > /dev/null 2>&1
part() { timeout -k 3 70 godot --headless --path . --script res://check.gd -- "$1" > "/tmp/dig_$1.log" 2>&1; }
part shape & part mine & part save & part room &
wait
timeout -k 3 70 godot --headless --path . --script res://rooms.gd > /tmp/dig_rooms.log 2>&1
timeout -k 3 90 godot --headless --path . --script res://feel.gd > /tmp/dig_feel.log 2>&1
part speed
part big
cat /tmp/dig_shape.log /tmp/dig_mine.log /tmp/dig_save.log /tmp/dig_room.log /tmp/dig_rooms.log /tmp/dig_feel.log /tmp/dig_speed.log /tmp/dig_big.log | grep -vE '^$|^Godot'
! cat /tmp/dig_*.log | grep -qE 'FAIL|ERROR'
