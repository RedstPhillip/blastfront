#!/bin/bash
# Records a bot duel with sound, invisibly: run_reel.sh <name> [KEY=VALUE ...]   (keys: see reel.gd)
# Result: $WORK_DIR/reels/<name>/reel.mp4 and audio.wav.
#
# Runs in its own project copy ($WORK_DIR/mirror_reel) whose real-time clock is swapped for a frame clock, so
# hitstop and slow motion last exactly as long as in the real game however slowly the frames render. The
# player in slot 1 is a bot there but gets the camera and recoil feedback of a local player.
source "$(dirname "${BASH_SOURCE[0]}")/env.sh"
NAME="$1"; shift
REEL="$WORK_DIR/mirror_reel"
OUT="$WORK_DIR/reels/$NAME"
mkdir -p "$OUT"
rm -f "$OUT"/frames.mjpeg "$OUT"/audio.*
if [ -z "$BF_NOSYNC" ]; then
	[ -d "$REEL/.godot" ] || { mkdir -p "$REEL"; cp -r "$MIRROR/.godot" "$REEL/.godot"; }
	sync_project_to "$REEL"
	# New classes and imports are only known to the mirror (import.sh).
	cp "$MIRROR"/.godot/{global_script_class_cache.cfg,uid_cache.bin} "$REEL/.godot/"
	cp -ru "$MIRROR/.godot/imported/." "$REEL/.godot/imported/"
	grep -rlE "Time\.get_ticks_[mu]sec\(\)" "$REEL/scenes" "$REEL/autoload" --include=*.gd | while read -r f; do
		sed -i -E 's/Time\.get_ticks_usec\(\)/int(Engine.get_process_frames() * 16666.67)/g; s/Time\.get_ticks_msec\(\)/int(Engine.get_process_frames() * 16.66667)/g' "$f"
	done
	sed -i 's/_player.control_mode == GameSettings.CONTROL_LOCAL/int(_player.player_slot) == 1/' "$REEL/scenes/hands/gun/gun.gd"
	awk '/^func _is_local_view_player/{print; print "\treturn int(player_slot) == 1"; next} {print}' "$REEL/scenes/player/player.gd" > "$REEL/p.tmp" && mv "$REEL/p.tmp" "$REEL/scenes/player/player.gd"
fi
cp "$TESTING_DIR/overrides/hidden.cfg" "$REEL/override.cfg"
(
	cd "$REEL" || exit 1
	for pair in "$@"; do export "${pair?}"; done
	export BF_ONSCREEN=1
	timeout "${TIMEOUT:-170}" nice -n 10 "$GODOT" --path . --audio-driver Dummy --fixed-fps 60 --write-movie "$(native_path "$OUT/audio.avi")" \
		-s "res://tools/testing/reel.gd" -- flags=none "seed=${SEED:-1}" scenario=reel "out=$(native_path "$OUT")" > "$OUT/log.txt" 2>&1
	echo "exit $?"
	FROM="${REEL_FROM:-3}"; RATE=$((60 / ${REEL_STEP:-2}))
	ffmpeg -y -loglevel error -ss "$FROM" -i "$OUT/audio.avi" -vn "$OUT/audio.wav"
	[ -s "$OUT/frames.mjpeg" ] && ffmpeg -y -loglevel error -f mjpeg -r "$RATE" -i "$OUT/frames.mjpeg" -i "$OUT/audio.wav" -c:v libx264 -crf 19 -pix_fmt yuv420p -c:a aac -strict -2 -shortest "$OUT/reel.mp4"
)
grep -E "SCRIPT ERROR|Parse Error|SHADER ERROR" "$OUT/log.txt" | sort | uniq -c | head
ls -la "$OUT"
