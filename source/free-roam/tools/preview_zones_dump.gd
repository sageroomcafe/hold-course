extends SceneTree
## Run from game-freeroam/: godot --headless --fixed-fps 60 --path . -s ../build-freeroam/tools/preview_zones_dump.gd -- OUTDIR
## Free-roam pace (a ring every 3.5 s) through 4 areas, 12 s each: open sky, nebula, ring field, the quiet.
## Applies the ZONES sound-mood numbers from scripts/main.gd (drone body/overtone dB + wind dB) with
## 3 s crossfades, exactly like _update_zones would with ZONE_SOUND_MOOD on.
const SPACING := 3.5
const FIRST := 1.5
const SEG := 12.0
const LENGTH := 54.0
var tones
var main_script
var out := ""
var t := 0.0
var next_i := 0
var combo := 0
var log_ := []
var kinds := []
var started := false
var moods := []
var wind_t := 0.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0] if args.size() > 0 else "/tmp/hc_zone_preview"
	DirAccess.make_dir_recursive_absolute(out)
	main_script = load("res://scripts/main.gd")
	var zones: Array = main_script.get_script_constant_map()["ZONES"]
	moods = [[0.0, 0.0, 0.0]]
	var off := OS.get_environment("HC_MOOD_OFF") == "1"   # A/B: same run, no zone shifts (what is live)
	for z in zones:
		moods.append([0.0, 0.0, 0.0] if off else [float(z["body_db"]), float(z["over_db"]), float(z["wind_db"])])
	tones = load("res://scripts/portal_tones.gd").new()
	tones.record = true
	root.add_child(tones)

func _start() -> void:
	tones.finish_jobs()
	tones.rng.seed = 20261122
	tones.reset()
	tones.start_drone()

func _mood(tt: float) -> Array:
	var i := clampi(int(tt / SEG), 0, 3)
	var a: Array = moods[i]
	var into := tt - i * SEG
	if i > 0 and into < 3.0:
		var prev: Array = moods[i - 1]
		var k := smoothstep(0.0, 3.0, into)
		return [lerpf(prev[0], a[0], k), lerpf(prev[1], a[1], k), lerpf(prev[2], a[2], k)]
	return a

func _process(delta: float) -> bool:
	if not started:
		started = true
		_start()
		return false
	t += delta
	var m := _mood(t)
	tones.mood_body_db = m[0]
	tones.mood_over_db = m[1]
	wind_t -= delta
	if wind_t <= 0.0:
		wind_t = 0.05
		tones._log({"type": "wind", "db": -24.0 + m[2]})
	if t >= FIRST + next_i * SPACING and t < SEG * 4.0:
		combo += 1
		tones.play_pass(mini(combo, 8), next_i % 4, tones.rng.randf_range(-1.5, 1.5))
		if tones.last_kind == "tone":
			log_.append(tones.last_note)
		kinds.append(tones.last_kind)
		next_i += 1
	if t >= LENGTH:
		_finish()
		quit()
		return true
	return false

func _finish() -> void:
	var bufs := {}
	for k in tones.buffers:
		var w: AudioStreamWAV = tones.buffers[k]
		w.save_to_wav(out.path_join(k + ".wav"))
		bufs[k] = w.get_length()
	var f := FileAccess.open(out.path_join("events.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify({"events": tones.events, "buffers": bufs, "length": LENGTH,
		"notes": log_, "kinds": kinds, "synth_ms": tones.synth_ms}))
	f.close()
