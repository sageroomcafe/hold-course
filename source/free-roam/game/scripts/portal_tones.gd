class_name HoldPortalTones
extends Node
## Portal tones + drone bed, synthesized in code at startup (no audio files).
## 2026-11-01 v1 (Daniel): every portal plays a different, hypnotic / soothing tone.
## 2026-11-01 v2 (Daniel): "a little more fluffy, something you can listen to on repeat"
##   (tuning per BioPlay Bridge + BioForge notes):
##   * A=440, D major pentatonic. Melody = weighted random walk over D4..D5 (favours D/A/E over
##     F#/B), mostly stepwise, no leap > a major 6th, never the same note twice in a row,
##     phrases of 8 portals that always land on D or A.
##   * Soft warm voices: sine + a few soft low harmonics, two-stage pad attack (tiny -12 dB
##     transient, then a 110-140 ms bloom), 2-3 s release, LP bell ~3.5 kHz + -4 dB high
##     shelf above ~3.75 kHz baked into the partial weights.
##   * Two detuned fundamentals (+-3 cents, unequal mix -> ~1-2 Hz slow beating); none on high notes.
##   * Combo = richer, not louder: x3+ adds a 5th (or octave) below, x6+ a quiet low-passed
##     octave shimmer (-14 dB). Missed portal = a very soft low note.
##   * Drone: D3 (beating pair) + quiet A3/D4 overtone (so phone speakers hear it), slow
##     brightness drift (0.07 Hz) and a gentle 10 s swell (5 s up / 5 s down).
## 2026-11-01 v2 (Daniel): "Add reverb to the sound make it 90% wet, 10% dry", then
## 2026-11-02 "Make the reverb longer and bigger" (still 90/10):
##   * Every tone buffer (3 voices, combo harmony/shimmer, miss note) is run once through a
##     baked stereo reverb: 40 ms pre-delay -> 4 diffusion allpasses -> 8-line feedback delay
##     network (Hadamard mix, 45-110 ms lines = big room, one-pole 2.5 kHz damping in every
##     loop) -> 2 allpasses per channel, 130 Hz wet high-pass (no mud), moderate width (mono-sum
##     loss ~1-2 dB for phone speakers). RT60 8 s at DC = ~6.6 s around A4, ~3 s at 1-2 kHz,
##     much shorter above = soft and dark. It runs at 7350 Hz (tones have nothing above
##     ~2.2 kHz before pitching), then is resampled to 11025 Hz with a 3 kHz low-pass and
##     stored at 11025 Hz (half the memory). Mix: 10 % dry + 90 % wet, wet energy-matched.
##   * Round-robin: 4 variants per voice = the reverbed buffer as is, mirrored L/R, narrower +
##     darker, mirrored + a bit wider (so the reverb runs only 5 times); per hit level +-1.5 dB.
##   * Echoes (0.43/0.86 s) dropped with the big reverb: they only blurred the long tail
##     (ECHO const can bring them back).
##   * Max 12 notes sounding (tails ~8-9 s); the oldest is stolen with a 300 ms fade.
##   * Drone left dry: it is already a slow pad, reverb would only blur it.
## 2026-11-02 v2 (Daniel): "sound every couple portals, the ones in between a satisfying SFX
## that sounds like the portal looks / like going through it":
##   * play_pass(): 1st, 3rd, 5th ... portal passed = melody tone (melody, voices and 8-tone
##     phrases advance only on tones; combo layers unchanged); 2nd, 4th ... = pass-through SFX.
##   * SFX (_synth_sfx) = flying through a glowing neon tube: an airy whoosh (noise band-pass
##     sweeping up as the ring rushes in, down as it is behind you), a warm low-passed neon hum
##     on the ring colour's note (cyan A3, magenta F#3, amber D3, green E3, all D-pentatonic)
##     that swells as you pass, and 4 soft sparkle pings on that colour's notes. 35 % wet in
##     the same reverb (crisp but in the same space), 4 colours x 2 sides = 8 buffers; the dry
##     part leans to the side of the ring you passed closer to. Missed portal unchanged.
## 2026-11-02 v2 (Daniel): "randomize the sounds a bit so it's not the same thing over again":
##   * SFX is now layered at play time from small baked parts (all 35 % wet): 3 whoosh takes
##     (different sweep speed / peak, x2 sides), 2 neon-hum shapes (short / long swell) and one
##     sparkle ping. Per hit: whoosh take (never the same twice running) at pitch 0.82-1.2
##     (= sweep speed/peak +-20 %), side from the ship offset (random when near the centre);
##     hum note picked from 3 in-key notes per colour (its note, a 5th, an octave), random shape,
##     not the same note+shape twice running; 2-5 sparkle pings, random pentatonic notes from the
##     colour's set, random order and timing, each on a random side; +-1.5 dB and +-4 cents.
##   * Tones: weighted random voice (never the same voice 3x running), +-3 cents, ~15 % of tones
##     add a soft grace note one pentatonic step up (or down at the top), 0.13-0.19 s later
##     (not on phrase ends; the next melody note avoids it).
##   * Alternation: tone / SFX, but ~1 in 6 passes (at most once every 4) the last kind repeats
##     (tone-tone or sfx-sfx): never 3 of a kind, a tone at least every 3 portals.
## Startup: a dry mono fallback of each voice + the drone are built in _ready; the reverbed
## buffers are built a few ms per frame afterwards (8 ms on the start screen, 2 ms while flying);
## until a voice's reverb is ready its dry fallback plays.
## build/tools/render_portal_preview.py renders a listening preview from THIS file
## (it runs build/tools/preview_dump.gd in Godot headless and mixes the recorded events).

const RATE := 22050
const A4 := 440.0
const PENT := [0, 2, 4, 7, 9]           ## D E F# A B: semitones above D
## Melody notes are pentatonic steps from D4: 0 D4, 1 E4, 2 F#4, 3 A4, 4 B4, 5 D5
const MEL_LO := 0
const MEL_HI := 5
const DEGREE_WEIGHT := [1.0, 0.8, 0.45, 1.0, 0.45]   ## D, E, F#, A, B
const STEP_WEIGHT := [0.0, 1.0, 0.45, 0.15, 0.05]    ## by |steps| 1..4 (0 = never repeat)
const MAX_LEAP := 9                     ## semitones (major 6th)
const PHRASE := 8                       ## every 8th portal ends the phrase on D or A
const BACKTRACK := 0.35                 ## weight for returning to the note two back (less ping-pong)

const VOICE_NAMES := ["glass", "breath", "marimba"]
## base Hz (pitch_scale 1.0), length s, attack s, transient s (0 = none), decay 1/s,
## low-pass Hz, level dB, partials [ratio, amp, extra decay 1/s]
const VOICES := [
	{"base": 440.0, "len": 3.2, "tail": 5.6, "attack": 0.11, "click": 0.007, "decay": 1.7, "lp": 3500.0, "db": 0.0,
		"partials": [[1.0, 1.0, 0.0], [2.0, 0.30, 0.8], [3.0, 0.10, 1.6], [4.0, 0.035, 2.4]]},
	{"base": 440.0, "len": 3.2, "tail": 5.6, "attack": 0.14, "click": 0.006, "decay": 1.5, "lp": 3500.0, "db": 0.0,
		"partials": [[1.0, 1.0, 0.0], [2.0, 0.16, 0.4], [3.0, 0.14, 0.7], [5.0, 0.03, 1.5]]},
	{"base": 440.0, "len": 2.6, "tail": 5.6, "attack": 0.01, "click": 0.0, "decay": 2.4, "lp": 2500.0, "db": -5.0,
		"partials": [[1.0, 1.0, 0.0], [2.0, 0.08, 1.0], [4.0, 0.12, 5.0]]},
]
## low pad for the combo harmony + missed-portal note (A3 base), shimmer (A5 base, no detune)
const HARMONY := {"base": 220.0, "len": 3.4, "tail": 6.0, "attack": 0.14, "click": 0.006, "decay": 1.4, "lp": 3000.0, "db": 0.0,
		"partials": [[1.0, 1.0, 0.0], [2.0, 0.14, 0.4], [3.0, 0.08, 0.8]]}
const SHIMMER := {"base": 880.0, "len": 2.6, "tail": 5.6, "attack": 0.12, "click": 0.0, "decay": 1.8, "lp": 3000.0, "db": 0.0,
		"partials": [[1.0, 1.0, 0.0], [2.0, 0.04, 1.0]]}
## round-robin variants of each reverbed voice: [mirror L/R, stereo width scale, extra low-pass Hz (0 = none)]
const VARIANTS := [[false, 1.0, 0.0], [true, 1.0, 0.0], [false, 0.7, 2970.0], [true, 1.15, 3630.0]]
const DETUNE_CENTS := 3.0
const DETUNE_MIX := 0.75               ## level of the -cents voice (the +cents voice gets the rest)
const SHELF_F := 3750.0                 ## master high shelf corner
const SHELF_DB := -4.0
## baked reverb (see header)
const RV_DRY := 0.10
const RV_WET := 0.90
const RV_DECIM := 3                     ## reverb runs at RATE / 3 = 7350 Hz
const RV_OUT_RATE := 11025              ## reverbed buffers are stored at 11025 Hz (all content < 3.5 kHz)
const RV_RT60 := 8.0                    ## s, at DC; the loop damping brings it to ~6.5 s around A4
const RV_DAMP_HZ := 2500.0              ## one-pole low-pass inside every delay loop
const RV_PREDELAY := 0.04
## 8 long lines (45-110 ms, primes at 7350 Hz) = a bigger room
const RV_LINES := [331, 389, 449, 509, 571, 631, 701, 809]
const RV_AP_IN := [113, 83, 59, 37]     ## 4 input diffusion allpasses (15, 11, 8, 5 ms)
const RV_AP_OUT_L := [73, 47]           ## per-channel decorrelation allpasses
const RV_AP_OUT_R := [79, 43]
const RV_AP_G := 0.65
const RV_WIDTH := 0.6                   ## side level (0 = mono, 1 = full); keeps mono-sum loss ~2 dB
const RV_HP_HZ := 130.0                 ## wet high-pass: keeps the long tail from getting muddy
const RV_OUT_LP := 3000.0               ## after upsampling: nothing bright above ~3.5 kHz
const RV_END_FADE := 0.8
## Echoes: dropped for the big reverb (a 6-7 s tail already repeats/smears; echoes only blurred it).
## Kept as an option: [[delay s, level dB], ...]
const ECHO := []
const PEAK := 0.5                       ## buffer normalisation
const LAYER_DB := -3.3                  ## main note level (before the voice's own "db")
const HIT_JITTER_DB := 1.5
const HARMONY_DB := -7.0                ## relative to the main note
const SHIMMER_DB := -14.0
const MISS_DB := -15.0
const MAX_VOICES := 12                  ## long reverb tails: 12 notes, oldest stolen with a fade
const STEAL_FADE := 0.3
const POOL := 48                        ## a layered SFX uses up to 7 players
## drone: two seamless 2 s loops (every frequency has whole cycles in 2 s)
const DRONE_BODY := [[146.5, 0.5], [147.0, 0.5]]       ## D3 pair, 0.5 Hz slow beat
const DRONE_OVER := [[220.0, 0.6], [293.5, 0.4]]       ## A3 + D4 overtone (phone speakers)
const DRONE_DB := -24.0                 ## body level: drone alone peaks ~-24 dBFS, ~-32 LUFS (preview)
const DRONE_OVER_DB := -4.0             ## overtone relative to body
const DRONE_SWELL_DB := 2.0             ## +-, 10 s period (5 s up, 5 s down)
const DRONE_SWELL_HZ := 0.1
const DRONE_DRIFT_DB := 3.0             ## +- overtone level = slow brightness drift
const DRONE_DRIFT_HZ := 0.07
const DRONE_FADE_IN := 3.0
## ---- portal pass-through SFX (2026-11-02): every 2nd portal passed plays a tone, the ones in
## between this "flying through a neon ring" sound (see header).
const SFX_LEN := 0.9                    ## dry length (s)
const SFX_TAIL := 3.0                   ## reverb tail kept after it (s)
const SFX_DRY := 0.65                   ## moderate reverb: 65 % dry / 35 % wet (wet energy-matched)
const SFX_WET := 0.35
const SFX_PAN := 0.3                    ## dry part leans to the side of the ring you passed closer to
const SFX_DB := 0.0                    ## level vs the tones (matched in the preview)
const SFX_JITTER_DB := 1.5
const SFX_DRY_DB := -3.0                ## the dry fallback (first seconds only) is denser than the reverbed
const SFX_MIX := [1.6, 0.16, 1.1]        ## whoosh, neon hum, sparkle (dry levels)
## randomized SFX layers (each baked once, layered and varied at play time)
const SFX_WHOOSH := [[0.085, 1350.0, 0.13], [0.115, 1600.0, 0.16], [0.15, 1200.0, 0.2]]   ## peak t, top Hz, decay
const SFX_WHOOSH_SPEED := [0.82, 1.2]    ## per-hit pitch_scale range (sweep speed + peak)
const SFX_HUM_BASE := 185.0              ## hum buffer is baked on F#3, pitched per hit
const SFX_HUM_SHAPES := [[0.09, 0.22, 0.9], [0.24, 0.45, 1.3]]   ## attack, decay tau, length
const SFX_PING_BASE := 587.33            ## D5
const SFX_PINGS := [2, 5]                ## pings per hit (min, max)
const SFX_PING_T := [0.06, 0.42]         ## ping start window (s after the whoosh)
const SFX_CENTS := 4.0                   ## per-layer pitch jitter
const SFX_CENTRE_X := 0.4                ## |offset| below this: random side
const SFX_LAYER_DB := 1.2                ## whole layered SFX level (matched in the preview)
const SFX_REF := 1.0
const TONE_CENTS := 3.0
const VOICE_WEIGHT := [1.0, 0.85, 0.6]   ## glass, breath, marimba
const GRACE_P := 0.15
const GRACE_DB := -6.0
const GRACE_T := [0.13, 0.19]
const SWAP_P := 1.0 / 6.0                ## chance the last kind repeats (tone-tone / sfx-sfx)
const SWAP_GAP := 4                      ## passes between two such repeats
## per portal colour, in main.gd PORTAL_COLORS order (cyan, magenta, amber, green):
## neon hum pitch (D-major-pentatonic, A4 = 440) + sparkle notes (semitones above D5)
## "hums": in-key hum notes to pick from per hit (own note first = most likely, a 5th, an octave);
## "pool": sparkle notes picked from per hit (semitones above D5, D-pentatonic)
const SFX_COLORS := [
	{"hum": 220.0, "sparkle": [7, 12, 16, 19], "hums": [220.0, 164.81, 110.0], "pool": [7, 12, 4, 9, 16]},     # cyan: cool, open -> A
	{"hum": 185.0, "sparkle": [4, 9, 16, 12], "hums": [185.0, 123.47, 246.94], "pool": [4, 9, 16, 11, 2]},    # magenta -> F#
	{"hum": 146.83, "sparkle": [0, 7, 12, 4], "hums": [146.83, 110.0, 293.66], "pool": [0, 7, 12, 4, 9]},     # amber: warm, home -> D
	{"hum": 164.81, "sparkle": [2, 9, 14, 7], "hums": [164.81, 123.47, 246.94], "pool": [2, 9, 14, 7, 11]},   # green -> E
]
const HUM_WEIGHT := [0.5, 0.3, 0.2]
const BG_BUDGET_START_MS := 8.0         ## background synthesis per frame on the start screen
const BG_BUDGET_FLY_MS := 2.0           ## ... and while flying
const BLK := 32                         ## envelope control block (samples)

var buffers := {}                       ## name -> AudioStreamWAV
var players: Array[AudioStreamPlayer] = []
var drone_body: AudioStreamPlayer
var drone_over: AudioStreamPlayer
var rng := RandomNumberGenerator.new()
var step := 0                           ## portals played this flight
var last_note := 0
var last_voice := -1
var note_hist: Array[int] = []
var voice_hist: Array[int] = []
var pass_i := 0                         ## portals passed this flight (tone on odd, SFX on even)
var last_kind := ""                     ## "tone" / "sfx" (browser test hook)
var kind_hist: Array[String] = []
var _sfx_ready: Array = [false, false, false, false]
var sfx_mix: Array = SFX_MIX.duplicate()   ## (var so tools can solo a layer)
var _whoosh_ready: Array = []           ## built whoosh take indices
var _hum_ready: Array = []              ## built hum shape indices
var _ping_ready := false
var _last_whoosh := -1
var _last_hum := ""
var _since_swap := 99
var _grace_k := -99                     ## last grace note (the next melody note avoids it)
var grace_count := 0
var sfx_layers := 0                     ## players used by the last SFX (test hook)
var synth_ms := 0.0                     ## time spent synthesizing in _ready
var synth_total_ms := 0.0               ## including the background variants
var record := false                     ## preview renderer: log events instead of playing
var events: Array = []

var _clock := 0.0
var _pending: Array = []                ## [time_left, note_id, buffer name, pitch, db]
var _notes: Array = []                  ## [note_id, end_time, player indices]
var _note_id := 0
var _p_free_at := PackedFloat32Array()
var _p_note := PackedInt32Array()
var _p_start := PackedFloat32Array()
var _jobs: Array = []                   ## background builds [buffer name, voice or -1, spec, detune cents, seed]
var _ready_variants: Array = []         ## per voice: list of built (reverbed) variant indices
var _budget_us := int(BG_BUDGET_START_MS * 1000.0)
var _slice_t0 := 0
var _gain_db := {}                      ## buffer name -> playback offset that brings its peak to PEAK
var _rr := [0, 0, 0]
var _drone_on := false
var _drone_t := 0.0
var _drone_upd := 0.0
## free roam: per-zone drone mood offsets in dB (main.gd sets them only when ZONE_SOUND_MOOD is on)
var mood_body_db := 0.0
var mood_over_db := 0.0

func _ready() -> void:
	rng.randomize()
	var t0 := Time.get_ticks_usec()
	for v in VOICES.size():
		_ready_variants.append([])
		var src: PackedFloat32Array = _synth(VOICES[v], DETUNE_CENTS, 1.0, 11)
		buffers["v%d_dry" % v] = _to_wav(src, PEAK / _peak(src), false)   # fallback until reverbed
		_jobs.append(["v%d" % v, v, VOICES[v], DETUNE_CENTS, 11])
	buffers["drone_body"] = _make_loop(DRONE_BODY)
	buffers["drone_over"] = _make_loop(DRONE_OVER)
	# pass-through SFX: a dry one first (fallback, ~15 ms, built in the background so startup
	# does not grow), then the reverbed one per portal colour
	_jobs.push_front(["sfx_dry", -1, {"sfx_dry": 2}, 0.0, 101])
	_jobs.append(["harm", -1, HARMONY, DETUNE_CENTS, 5])   # combo x3+ layer and the miss note
	# SFX layers: one full set first (whoosh, hum, ping), then the extra takes
	for l in [["w", 0], ["h", 0], ["p", 0], ["w", 1], ["h", 1], ["w", 2]]:
		_jobs.append(["sfx_" + l[0] + str(l[1]), -1, {"sfxl": l[0], "i": l[1]}, 0.0, 111 + l[1]])
	_jobs.append(["shim", -1, SHIMMER, 0.0, 7])
	synth_ms = (Time.get_ticks_usec() - t0) / 1000.0
	synth_total_ms = synth_ms
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	_p_free_at.resize(POOL)
	_p_note.resize(POOL)
	_p_start.resize(POOL)
	_p_note.fill(-1)
	drone_body = AudioStreamPlayer.new()
	drone_body.stream = buffers["drone_body"]
	drone_body.volume_db = -80.0
	add_child(drone_body)
	drone_over = AudioStreamPlayer.new()
	drone_over.stream = buffers["drone_over"]
	drone_over.volume_db = -80.0
	add_child(drone_over)
	if not record:
		_build_background()   # coroutine: a few ms per frame

## semitones above D4 for a pentatonic step k (0 = D4, 5 = D5, -1 = B3 ...)
static func note_semis(k: int) -> int:
	var o := floori(float(k) / 5.0)
	return PENT[k - o * 5] + 12 * o

static func ratio_for(semis_from_d4: int, base_f: float) -> float:
	return A4 * pow(2.0, (semis_from_d4 - 7) / 12.0) / base_f

## kept for older callers: pitch ratio of step k relative to D4
static func note_ratio(k: int) -> float:
	return pow(2.0, note_semis(k) / 12.0)

func reset() -> void:
	step = 0
	last_voice = -1
	note_hist.clear()
	voice_hist.clear()
	pass_i = 0
	kind_hist.clear()
	_since_swap = 99
	_grace_k = -99
	_pending.clear()

func start_drone() -> void:
	_budget_us = int(BG_BUDGET_FLY_MS * 1000.0)
	if not _drone_on:
		_drone_on = true
		_drone_t = 0.0
		if not record:
			drone_body.play()
			drone_over.play()
		_log({"type": "drone_start"})

## Called once per portal flown through: odd passes (1st, 3rd ...) play the melody tone, the
## ones in between the neon pass-through SFX. color_i = portal colour index (PORTAL_COLORS),
## offset_x = ship x minus ring centre x (picks which side the whoosh leans to).
func play_pass(mult: int, color_i: int, offset_x: float) -> void:
	pass_i += 1
	var kind := "tone"
	if pass_i > 1:
		kind = "sfx" if last_kind == "tone" else "tone"
		var n := kind_hist.size()
		var double := n >= 2 and kind_hist[n - 1] == kind_hist[n - 2]
		if not double and _since_swap >= SWAP_GAP and rng.randf() < SWAP_P:
			kind = last_kind   # tone-tone or sfx-sfx, never 3 in a row
			_since_swap = 0
		else:
			_since_swap += 1
	if kind == "tone":
		play_portal(mult)
	else:
		play_sfx(color_i, offset_x)
	last_kind = kind
	kind_hist.append(last_kind)
	if kind_hist.size() > 16:
		kind_hist.pop_front()

func _cents(c: float) -> float:
	return pow(2.0, rng.randf_range(-c, c) / 1200.0)

func _jit() -> float:
	return rng.randf_range(-SFX_JITTER_DB, SFX_JITTER_DB)

static func _pick_w(r: RandomNumberGenerator, w: Array) -> int:
	var x: float = r.randf() * w.reduce(func(a, b): return a + b, 0.0)
	for i in w.size():
		x -= w[i]
		if x <= 0.0:
			return i
	return w.size() - 1

func play_sfx(color_i: int, offset_x: float) -> void:
	var c := posmod(color_i, SFX_COLORS.size())
	if _whoosh_ready.is_empty():
		sfx_layers = 1
		if buffers.has("sfx_dry"):   # first seconds: the dry fallback
			_note_parts([[0.0, "sfx_dry", _cents(SFX_CENTS), SFX_DB + _jit()]])
		return
	var spec: Dictionary = SFX_COLORS[c]
	var side := 0 if offset_x >= 0.0 else 1
	if absf(offset_x) < SFX_CENTRE_X:
		side = rng.randi() % 2
	var takes: Array = _whoosh_ready.filter(func(t): return t != _last_whoosh)
	if takes.is_empty():
		takes = _whoosh_ready
	var take: int = takes[rng.randi() % takes.size()]
	_last_whoosh = take
	var parts: Array = [[0.0, "sfx_w%d_%d" % [take, side],
		rng.randf_range(SFX_WHOOSH_SPEED[0], SFX_WHOOSH_SPEED[1]), SFX_LAYER_DB + _jit()]]
	if not _hum_ready.is_empty():
		var key := _last_hum
		var hi := 0
		var sh := 0
		for _t in 6:   # not the same hum note + shape twice in a row
			hi = _pick_w(rng, HUM_WEIGHT)
			sh = _hum_ready[rng.randi() % _hum_ready.size()]
			key = "%d_%d_%d" % [c, hi, sh]
			if key != _last_hum:
				break
		_last_hum = key
		var hf: float = spec["hums"][hi]
		parts.append([rng.randf_range(0.0, 0.04), "sfx_h%d" % sh, hf / SFX_HUM_BASE * _cents(SFX_CENTS), SFX_LAYER_DB + _jit()])
	if _ping_ready:
		var pool: Array = (spec["pool"] as Array).duplicate()
		var cnt := rng.randi_range(SFX_PINGS[0], SFX_PINGS[1])
		var ts: Array = []
		for q in cnt:
			ts.append(rng.randf_range(SFX_PING_T[0], SFX_PING_T[1]))
		ts.sort()
		var prev := -1
		for q in cnt:
			var semi: int = pool[rng.randi() % pool.size()]
			if semi == prev:
				semi = pool[(pool.find(semi) + 1 + rng.randi() % (pool.size() - 1)) % pool.size()]
			prev = semi
			parts.append([ts[q], "sfx_p_%d" % (rng.randi() % 2), pow(2.0, semi / 12.0) * _cents(SFX_CENTS),
				SFX_LAYER_DB + _jit() - 1.5 * q / maxf(cnt - 1, 1.0)])
	sfx_layers = parts.size()
	_note_parts(parts)

## Melody tone (+ combo layers). mult = current combo multiplier (1..8).
func play_portal(mult: int) -> void:
	var k := _next_note()
	var phrase_end := (step % PHRASE) == PHRASE - 1
	var vw: Array = VOICE_WEIGHT.duplicate()
	var nv := voice_hist.size()
	if nv >= 2 and voice_hist[nv - 1] == voice_hist[nv - 2]:
		vw[voice_hist[nv - 1]] = 0.0   # never the same voice 3x in a row
	var voice := _pick_w(rng, vw)
	step += 1
	last_note = k
	last_voice = voice
	note_hist.append(k)
	voice_hist.append(voice)
	if note_hist.size() > 16:
		note_hist.pop_front()
		voice_hist.pop_front()
	var semis := note_semis(k)
	var vars: Array = _ready_variants[voice]
	var buf := "v%d_dry" % voice
	if not vars.is_empty():
		buf = "v%d_%d" % [voice, vars[_rr[voice] % vars.size()]]
		_rr[voice] += 1
	var echo_buf := "v%d_echo" % voice if buffers.has("v%d_echo" % voice) else buf
	if ECHO.is_empty():
		echo_buf = ""
	var db: float = LAYER_DB + float(VOICES[voice]["db"]) + rng.randf_range(-HIT_JITTER_DB, HIT_JITTER_DB)
	var pitch := ratio_for(semis, VOICES[voice]["base"]) * _cents(TONE_CENTS)
	_grace_k = -99
	if not phrase_end and step > 1 and rng.randf() < GRACE_P:
		# soft 2-note figure: the next pentatonic note up (down at the top of the range)
		var g := k + 1 if k < MEL_HI else k - 1
		_grace_k = g
		grace_count += 1
		var gp := ratio_for(note_semis(g), VOICES[voice]["base"]) * _cents(TONE_CENTS)
		_note_parts([[0.0, buf, pitch, db], [rng.randf_range(GRACE_T[0], GRACE_T[1]), buf, gp, db + GRACE_DB]])
	else:
		_note(buf, pitch, db, echo_buf)
	if mult >= 3 and buffers.has("harm"):
		var hs := semis - 7       # a 5th below if it is in the scale, else an octave below
		if not _in_scale(hs):
			hs = semis - 12
		_note("harm", ratio_for(hs, HARMONY["base"]), db + HARMONY_DB, "")
	if mult >= 6 and buffers.has("shim"):
		_note("shim", ratio_for(semis + 12, SHIMMER["base"]), db + SHIMMER_DB, "")

## Missed portal: one very soft low pad note an octave below the last melody note.
func play_miss() -> void:
	if not buffers.has("harm"):
		return
	var semis := note_semis(last_note) - 12
	_note("harm", ratio_for(semis, HARMONY["base"]), LAYER_DB + MISS_DB, "")

static func _in_scale(semis: int) -> bool:
	return PENT.has(posmod(semis, 12))

func _next_note() -> int:
	var prev := last_note if note_hist.size() > 0 else -99
	var prev2: int = note_hist[-2] if note_hist.size() > 1 else -99
	var phrase_end := (step % PHRASE) == PHRASE - 1
	var cands: Array[int] = []
	var weights: Array[float] = []
	for k in range(MEL_LO, MEL_HI + 1):
		if k == prev or k == _grace_k:
			continue
		var w: float = DEGREE_WEIGHT[posmod(k, 5)]
		if prev != -99:
			var d := absi(k - prev)
			if d >= STEP_WEIGHT.size() or absi(note_semis(k) - note_semis(prev)) > MAX_LEAP:
				continue
			w *= STEP_WEIGHT[d]
		if k == prev2:
			w *= BACKTRACK
		if phrase_end and posmod(k, 5) != 0 and posmod(k, 5) != 3:
			continue
		cands.append(k)
		weights.append(w)
	if cands.is_empty():
		return 0 if prev != 0 else 3
	var r: float = rng.randf() * weights.reduce(func(a, b): return a + b, 0.0)
	for i in cands.size():
		r -= weights[i]
		if r <= 0.0:
			return cands[i]
	return cands[-1]

func _note(buf: String, pitch: float, db: float, echo_buf: String) -> void:
	# voice cap: steal the oldest sounding note with a short fade
	_notes = _notes.filter(func(n): return n[1] > _clock)
	while _notes.size() >= MAX_VOICES:
		_steal(_notes.pop_front())
	_note_id += 1
	var stream: AudioStreamWAV = buffers[buf]
	var end := _clock + stream.get_length() / pitch
	var pis: Array = [_fire(buf, pitch, db)]
	if echo_buf != "" and not ECHO.is_empty():
		for e in ECHO.size():
			_pending.append([float(ECHO[e][0]), _note_id, echo_buf, pitch, db + float(ECHO[e][1])])
		end += float(ECHO[ECHO.size() - 1][0])
	_notes.append([_note_id, end, pis])

## One note made of several layers: [[delay s, buffer, pitch, db], ...] (delayed ones fire
## from _process and are stolen together with the note).
func _note_parts(parts: Array) -> void:
	_notes = _notes.filter(func(n): return n[1] > _clock)
	while _notes.size() >= MAX_VOICES:
		_steal(_notes.pop_front())
	_note_id += 1
	var end := _clock
	var pis: Array = []
	for pt in parts:
		var stream: AudioStreamWAV = buffers[pt[1]]
		end = maxf(end, _clock + float(pt[0]) + stream.get_length() / float(pt[2]))
		if float(pt[0]) <= 0.0:
			pis.append(_fire(pt[1], pt[2], pt[3]))
		else:
			_pending.append([float(pt[0]), _note_id, pt[1], pt[2], pt[3]])
	_notes.append([_note_id, end, pis])

func _steal(n: Array) -> void:
	for pi_ in n[2]:
		if _p_note[pi_] == n[0] and _p_free_at[pi_] > _clock:
			var p := players[pi_]
			_log({"type": "fade", "p": pi_, "dur": STEAL_FADE})
			_p_free_at[pi_] = _clock + STEAL_FADE + 0.02
			if not record:
				var tw := create_tween()
				tw.tween_property(p, "volume_db", -60.0, STEAL_FADE)
				tw.tween_callback(p.stop)
	var i := _pending.size() - 1
	while i >= 0:
		if _pending[i][1] == n[0]:
			_pending.remove_at(i)
		i -= 1

func _fire(buf: String, pitch: float, db: float) -> int:
	var best := 0
	for i in POOL:   # a free player, else the one that started longest ago
		if _p_free_at[i] <= _clock:
			best = i
			break
		if _p_start[i] < _p_start[best]:
			best = i
	var stream: AudioStreamWAV = buffers[buf]
	_p_free_at[best] = _clock + stream.get_length() / pitch
	_p_start[best] = _clock
	_p_note[best] = _note_id
	db += float(_gain_db.get(buf, 0.0))   # per-buffer level (reverbed buffers are not normalised)
	_log({"type": "play", "p": best, "buf": buf, "pitch": pitch, "db": db})
	if not record:
		var p := players[best]
		p.stream = stream
		p.pitch_scale = pitch
		p.volume_db = db
		p.play()
	return best

func _log(e: Dictionary) -> void:
	if record:
		e["t"] = _clock
		events.append(e)

func _process(delta: float) -> void:
	_clock += delta
	var i := _pending.size() - 1
	while i >= 0:
		_pending[i][0] -= delta
		if _pending[i][0] <= 0.0:
			var e: Array = _pending[i]
			_pending.remove_at(i)
			var pi_ := _fire(e[2], e[3], e[4])
			for n in _notes:
				if n[0] == e[1]:
					n[2].append(pi_)
					_p_note[pi_] = e[1]
		i -= 1
	if _drone_on:
		_drone_t += delta
		_drone_upd -= delta
		if _drone_upd <= 0.0:
			_drone_upd = 0.05
			var fade := minf(_drone_t / DRONE_FADE_IN, 1.0)
			var fade_db := -60.0 * (1.0 - fade * fade * (3.0 - 2.0 * fade)) if fade < 1.0 else 0.0
			var swell := -DRONE_SWELL_DB * cos(TAU * DRONE_SWELL_HZ * _drone_t)   # starts low, 5 s up / 5 s down
			var drift := DRONE_DRIFT_DB * sin(TAU * DRONE_DRIFT_HZ * _drone_t)
			var b := DRONE_DB + swell + fade_db + mood_body_db
			var o := DRONE_DB + DRONE_OVER_DB + swell + drift + fade_db + mood_over_db
			if not record:
				drone_body.volume_db = b
				drone_over.volume_db = o
			_log({"type": "drone", "body": b, "over": o})

## build every background buffer now (preview renderer: record mode, no coroutine running)
func finish_jobs() -> void:
	_budget_us = 1 << 50
	_build_background()

func _over() -> bool:
	return Time.get_ticks_usec() - _slice_t0 > _budget_us

func _next_slice() -> void:
	synth_total_ms += (Time.get_ticks_usec() - _slice_t0) / 1000.0
	var before := Time.get_ticks_usec()
	await get_tree().process_frame
	_slice_t0 = Time.get_ticks_usec()
	if not _drone_on:
		# start screen: 8 ms per frame, more on slow devices (40 % of the frame, max 20 ms)
		var frame_us := _slice_t0 - before + _budget_us
		_budget_us = clampi(int(frame_us * 0.4), int(BG_BUDGET_START_MS * 1000.0), 20000)

## Background builder (coroutine): dry synth -> reverb -> stereo variants (+ mono echo copy).
func _build_background() -> void:
	_slice_t0 = Time.get_ticks_usec()
	while not _jobs.is_empty():
		var j: Array = _jobs[0]
		var spec: Dictionary = j[2]
		if spec.has("sfx_dry"):
			var sd: PackedFloat32Array = await _synth_sfx(int(spec["sfx_dry"]), j[4])
			buffers["sfx_dry"] = _to_wav(sd, PEAK / _peak(sd), false)
			_gain_db["sfx_dry"] = SFX_DRY_DB
			_jobs.pop_front()
			continue
		if spec.has("sfxl"):
			var kind: String = spec["sfxl"]
			var li: int = spec["i"]
			var lp := {}
			if kind == "w":
				lp = {"len": SFX_LEN, "whoosh": sfx_mix[0], "peak_t": SFX_WHOOSH[li][0], "f_top": SFX_WHOOSH[li][1], "w_tau": SFX_WHOOSH[li][2]}
			elif kind == "h":
				lp = {"len": SFX_HUM_SHAPES[li][2], "hum": SFX_HUM_BASE, "hum_mix": sfx_mix[1], "hum_att": SFX_HUM_SHAPES[li][0], "hum_tau": SFX_HUM_SHAPES[li][1]}
			else:
				lp = {"len": 0.6, "pings": [[0.004, 0, 0.09 * sfx_mix[2]]]}
			var ldry: PackedFloat32Array = await _synth_sfx_p(lp, j[4])
			var raw_pk := _peak(ldry)
			var lw: Array = await _reverb_mix(ldry, SFX_TAIL, false, SFX_DRY, SFX_WET, SFX_PAN if kind != "h" else 0.0)
			# layers keep their relative (raw) levels: the reverb scaled the dry peak to 0.5
			var g := linear_to_db(2.0 * raw_pk / SFX_REF)
			var sides := 1 if kind == "h" else 2
			for q in sides:   # 0: leans right, 1: mirrored (leans left)
				var nm := ("sfx_w%d_%d" % [li, q]) if kind == "w" else (("sfx_p_%d" % q) if kind == "p" else "sfx_h%d" % li)
				buffers[nm] = await _wav_from(lw[0], q)
				_gain_db[nm] = g
			if kind == "w": _whoosh_ready.append(li)
			elif kind == "h": _hum_ready.append(li)
			else: _ping_ready = true
			_jobs.pop_front()
			continue
		var plan := _plan(spec, j[3], 1.0, j[4])
		while not _run(plan, maxi(_budget_us - (Time.get_ticks_usec() - _slice_t0), 0)):
			await _next_slice()
		var wet: Array = await _reverb_mix(plan["out"], float(spec["tail"]), j[1] >= 0, RV_DRY, RV_WET, 0.0)
		# wet = [interleaved v0, peak, interleaved v2, peak, interleaved v3, peak]
		var names: Array = [j[0]]
		if j[1] >= 0:
			names = ["v%d_0" % j[1], "v%d_1" % j[1], "v%d_2" % j[1], "v%d_3" % j[1]]
			if not ECHO.is_empty():
				names.append("v%d_echo" % j[1])
		for q in names.size():
			var src: int = [0, 0, 2, 4, 0][q]
			var mode: int = [0, 1, 0, 0, 2][q]   # stereo, stereo mirrored, mono (echo)
			buffers[names[q]] = await _wav_from(wet[src], mode)
			_gain_db[names[q]] = linear_to_db(PEAK / maxf(wet[src + 1], 0.0001))
			if j[1] >= 0 and q < VARIANTS.size():
				_ready_variants[j[1]].append(q)
		_jobs.pop_front()
	synth_total_ms += (Time.get_ticks_usec() - _slice_t0) / 1000.0

## Baked reverb: RV_DRY * dry + RV_WET * wet (wet energy-matched), as interleaved stereo at
## RV_OUT_RATE. Returns [v0, peak, v2, peak, v3, peak]; v2/v3 = the width/filter variants
## (VARIANTS), only when variants is true. Scaled so the dry would peak at 0.5.
func _reverb_mix(dry: PackedFloat32Array, tail_s: float, variants: bool, dry_g: float, wet_g: float, dry_pan: float) -> Array:
	var n_in := dry.size()
	var fs := float(RATE) / RV_DECIM
	var pd := int(RV_PREDELAY * fs)
	var m_n := n_in / RV_DECIM + int(tail_s * fs) + 2
	var wl := PackedFloat32Array()
	wl.resize(m_n + 2)
	var wr := PackedFloat32Array()
	wr.resize(m_n + 2)
	var L: Array = RV_LINES
	var d0 := PackedFloat32Array(); d0.resize(L[0])
	var d1 := PackedFloat32Array(); d1.resize(L[1])
	var d2 := PackedFloat32Array(); d2.resize(L[2])
	var d3 := PackedFloat32Array(); d3.resize(L[3])
	var d4 := PackedFloat32Array(); d4.resize(L[4])
	var d5 := PackedFloat32Array(); d5.resize(L[5])
	var d6 := PackedFloat32Array(); d6.resize(L[6])
	var d7 := PackedFloat32Array(); d7.resize(L[7])
	var n0: int = L[0]; var n1: int = L[1]; var n2: int = L[2]; var n3: int = L[3]
	var n4: int = L[4]; var n5: int = L[5]; var n6: int = L[6]; var n7: int = L[7]
	var p0 := 0; var p1 := 0; var p2 := 0; var p3 := 0; var p4 := 0; var p5 := 0; var p6 := 0; var p7 := 0
	var g0 := pow(10.0, -3.0 * n0 / (RV_RT60 * fs)); var g1 := pow(10.0, -3.0 * n1 / (RV_RT60 * fs))
	var g2 := pow(10.0, -3.0 * n2 / (RV_RT60 * fs)); var g3 := pow(10.0, -3.0 * n3 / (RV_RT60 * fs))
	var g4 := pow(10.0, -3.0 * n4 / (RV_RT60 * fs)); var g5 := pow(10.0, -3.0 * n5 / (RV_RT60 * fs))
	var g6 := pow(10.0, -3.0 * n6 / (RV_RT60 * fs)); var g7 := pow(10.0, -3.0 * n7 / (RV_RT60 * fs))
	var f0 := 0.0; var f1 := 0.0; var f2 := 0.0; var f3 := 0.0; var f4 := 0.0; var f5 := 0.0; var f6 := 0.0; var f7 := 0.0
	var da := 1.0 - exp(-TAU * RV_DAMP_HZ / fs)
	var h := 1.0 / sqrt(8.0)
	var A: Array = RV_AP_IN
	var ia := PackedFloat32Array(); ia.resize(A[0])
	var ib := PackedFloat32Array(); ib.resize(A[1])
	var ic := PackedFloat32Array(); ic.resize(A[2])
	var id := PackedFloat32Array(); id.resize(A[3])
	var na: int = A[0]; var nb_: int = A[1]; var nc_: int = A[2]; var nd_: int = A[3]
	var qa := 0; var qb := 0; var qc := 0; var qd := 0
	var la1 := PackedFloat32Array(); la1.resize(RV_AP_OUT_L[0])
	var la2 := PackedFloat32Array(); la2.resize(RV_AP_OUT_L[1])
	var ra1 := PackedFloat32Array(); ra1.resize(RV_AP_OUT_R[0])
	var ra2 := PackedFloat32Array(); ra2.resize(RV_AP_OUT_R[1])
	var nl1: int = RV_AP_OUT_L[0]; var nl2: int = RV_AP_OUT_L[1]; var nr1: int = RV_AP_OUT_R[0]; var nr2: int = RV_AP_OUT_R[1]
	var ql1 := 0; var ql2 := 0; var qr1 := 0; var qr2 := 0
	var ag := RV_AP_G
	var hpa := 1.0 - exp(-TAU * RV_HP_HZ / fs)
	var hl := 0.0
	var hr := 0.0
	var e_dry := 0.0
	var e_wet := 0.0
	var m_in := n_in / RV_DECIM
	for m in m_n - pd:
		if (m & 511) == 0 and _over():
			await _next_slice()
		var x := 0.0
		if m < m_in:
			var i3 := m * RV_DECIM
			x = (dry[i3] + dry[i3 + 1] + dry[i3 + 2]) * (1.0 / 3.0)
			e_dry += x * x
		# input diffusion (4 allpasses)
		var bo := ia[qa]; var y := bo - ag * x; ia[qa] = x + ag * y; qa += 1
		if qa == na: qa = 0
		bo = ib[qb]; x = bo - ag * y; ib[qb] = y + ag * x; qb += 1
		if qb == nb_: qb = 0
		bo = ic[qc]; y = bo - ag * x; ic[qc] = x + ag * y; qc += 1
		if qc == nc_: qc = 0
		bo = id[qd]; x = bo - ag * y; id[qd] = y + ag * x; qd += 1
		if qd == nd_: qd = 0
		# 8-line FDN with damping
		f0 += (d0[p0] - f0) * da; f1 += (d1[p1] - f1) * da; f2 += (d2[p2] - f2) * da; f3 += (d3[p3] - f3) * da
		f4 += (d4[p4] - f4) * da; f5 += (d5[p5] - f5) * da; f6 += (d6[p6] - f6) * da; f7 += (d7[p7] - f7) * da
		var s0 := f0 * g0; var s1 := f1 * g1; var s2 := f2 * g2; var s3 := f3 * g3
		var s4 := f4 * g4; var s5 := f5 * g5; var s6 := f6 * g6; var s7 := f7 * g7
		var a0 := s0 + s1; var a1 := s0 - s1; var a2 := s2 + s3; var a3 := s2 - s3
		var a4 := s4 + s5; var a5 := s4 - s5; var a6 := s6 + s7; var a7 := s6 - s7
		var b0 := a0 + a2; var b1 := a1 + a3; var b2 := a0 - a2; var b3 := a1 - a3
		var b4 := a4 + a6; var b5 := a5 + a7; var b6 := a4 - a6; var b7 := a5 - a7
		d0[p0] = (b0 + b4) * h + x; d1[p1] = (b1 + b5) * h - x; d2[p2] = (b2 + b6) * h + x; d3[p3] = (b3 + b7) * h - x
		d4[p4] = (b0 - b4) * h + x; d5[p5] = (b1 - b5) * h - x; d6[p6] = (b2 - b6) * h + x; d7[p7] = (b3 - b7) * h - x
		p0 += 1; p1 += 1; p2 += 1; p3 += 1; p4 += 1; p5 += 1; p6 += 1; p7 += 1
		if p0 == n0: p0 = 0
		if p1 == n1: p1 = 0
		if p2 == n2: p2 = 0
		if p3 == n3: p3 = 0
		if p4 == n4: p4 = 0
		if p5 == n5: p5 = 0
		if p6 == n6: p6 = 0
		if p7 == n7: p7 = 0
		# stereo taps -> 2 decorrelation allpasses per side -> wet high-pass -> width
		var ul := f0 - f2 + f4 - f6
		var ur := f1 - f3 + f5 - f7
		bo = la1[ql1]; var yl := bo - ag * ul; la1[ql1] = ul + ag * yl; ql1 += 1
		if ql1 == nl1: ql1 = 0
		bo = la2[ql2]; ul = bo - ag * yl; la2[ql2] = yl + ag * ul; ql2 += 1
		if ql2 == nl2: ql2 = 0
		bo = ra1[qr1]; var yr := bo - ag * ur; ra1[qr1] = ur + ag * yr; qr1 += 1
		if qr1 == nr1: qr1 = 0
		bo = ra2[qr2]; ur = bo - ag * yr; ra2[qr2] = yr + ag * ur; qr2 += 1
		if qr2 == nr2: qr2 = 0
		hl += (ul - hl) * hpa
		hr += (ur - hr) * hpa
		ul -= hl
		ur -= hr
		var mid := (ul + ur) * 0.5
		var side := (ul - ur) * 0.5 * RV_WIDTH
		wl[m + pd] = mid + side
		wr[m + pd] = mid - side
		e_wet += (mid * mid + side * side)
	var k := wet_g * sqrt(e_dry / maxf(e_wet, 1e-12))
	# resample to RV_OUT_RATE (wet 7350 -> 11025 linear, dry 22050 -> 11025 pair average),
	# 2-pole low-pass on the wet, mix, end fade, variants
	var sc := 0.5 / _peak(dry)
	k *= sc
	var dsc := dry_g * sc * 0.5
	var pan_l := cos((dry_pan + 1.0) * PI * 0.25) * sqrt(2.0)   # equal-power pan of the dry part
	var pan_r := sin((dry_pan + 1.0) * PI * 0.25) * sqrt(2.0)
	var n_out := (m_n - 2) * 3 / 2
	var o0 := PackedFloat32Array(); o0.resize(n_out * 2)
	var o2 := PackedFloat32Array(); o2.resize(n_out * 2 if variants else 0)
	var o3 := PackedFloat32Array(); o3.resize(n_out * 2 if variants else 0)
	var orate := float(RV_OUT_RATE)
	var la := 1.0 - exp(-TAU * RV_OUT_LP / orate)
	var a2: float = 1.0 - exp(-TAU * float(VARIANTS[2][2]) / orate)
	var a3: float = 1.0 - exp(-TAU * float(VARIANTS[3][2]) / orate)
	var w2: float = VARIANTS[2][1]
	var w3: float = VARIANTS[3][1]
	var l1 := 0.0; var l2 := 0.0; var r1 := 0.0; var r2 := 0.0
	var vl2 := 0.0; var vr2 := 0.0; var vl3 := 0.0; var vr3 := 0.0
	var fade_n := int(RV_END_FADE * orate)
	var pk0 := 0.0; var pk2 := 0.0; var pk3 := 0.0
	for i in n_out:
		if (i & 2047) == 0 and _over():
			await _next_slice()
		var m2 := i * 2
		var m := m2 / 3
		var fr := (m2 - m * 3) * (1.0 / 3.0)
		var xl := wl[m] + (wl[m + 1] - wl[m]) * fr
		var xr := wr[m] + (wr[m + 1] - wr[m]) * fr
		l1 += (xl - l1) * la; l2 += (l1 - l2) * la
		r1 += (xr - r1) * la; r2 += (r1 - r2) * la
		var dd := (dry[m2] + dry[m2 + 1]) * dsc if m2 + 1 < n_in else 0.0
		var vl := dd * pan_l + l2 * k
		var vr := dd * pan_r + r2 * k
		if i > n_out - fade_n:
			var fe := 0.5 + 0.5 * cos(PI * float(i - (n_out - fade_n)) / fade_n)
			vl *= fe
			vr *= fe
		o0[2 * i] = vl
		o0[2 * i + 1] = vr
		pk0 = maxf(pk0, maxf(absf(vl), absf(vr)))
		if variants:
			var mid := (vl + vr) * 0.5
			var side := (vl - vr) * 0.5
			vl2 += (mid + side * w2 - vl2) * a2; vr2 += (mid - side * w2 - vr2) * a2
			vl3 += (mid + side * w3 - vl3) * a3; vr3 += (mid - side * w3 - vr3) * a3
			o2[2 * i] = vl2
			o2[2 * i + 1] = vr2
			o3[2 * i] = vr3      # variant 3 is mirrored
			o3[2 * i + 1] = vl3
			pk2 = maxf(pk2, maxf(absf(vl2), absf(vr2)))
			pk3 = maxf(pk3, maxf(absf(vl3), absf(vr3)))
	return [o0, pk0, o2, pk2, o3, pk3]

## Dry "flying through a neon ring" sound (mono, RATE), sliced like the other background work:
##   * whoosh: noise through a band-pass that sweeps up 350 Hz -> ~1.5 kHz in ~0.11 s (the ring
##     rushing at you) and back down to 300 Hz (behind you), 4-pole 2.4 kHz low-pass, quick swell + fall;
##   * neon hum: two slightly detuned saws at the colour's pitch through a 700 Hz 2-pole low-pass
##     (warm electric buzz, no edge) that swells as you go through and fades in ~0.3 s;
##   * sparkle: 4 soft sine pings on the colour's pentatonic notes (D5..A6), scattered 70-350 ms.
func _synth_sfx(c: int, seed_: int) -> PackedFloat32Array:
	# the full (old) combined pass-through sound for colour c: dry fallback
	var spec: Dictionary = SFX_COLORS[c]
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var pings: Array = []
	for q in 4:
		pings.append([r.randf_range(0.07, 0.35), spec["sparkle"][q], 0.09 * r.randf_range(0.6, 1.0) * sfx_mix[2]])
	return await _synth_sfx_p({"len": SFX_LEN, "whoosh": sfx_mix[0], "peak_t": 0.11 + r.randf_range(-0.015, 0.015),
		"f_top": 1500.0 * r.randf_range(0.9, 1.1), "w_tau": 0.16, "hum": spec["hum"], "hum_mix": sfx_mix[1],
		"hum_att": 0.13, "hum_tau": 0.28, "pings": pings}, seed_)

## SFX layer synth. p: len; whoosh (mix, 0 = none), peak_t, f_top, w_tau; hum (Hz, 0 = none),
## hum_mix, hum_att, hum_tau; pings [[start s, semitones above D5, amp], ...]
func _synth_sfx_p(p: Dictionary, seed_: int) -> PackedFloat32Array:
	var n := int(float(p["len"]) * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var r := RandomNumberGenerator.new()
	r.seed = seed_
	var m_w: float = p.get("whoosh", 0.0)
	var hum_f: float = p.get("hum", 0.0)
	var m_h: float = p.get("hum_mix", 0.0) if hum_f > 0.0 else 0.0
	if m_w > 0.0 or m_h > 0.0:
		var peak_t: float = p.get("peak_t", 0.11)
		var f_top: float = p.get("f_top", 1500.0)
		var w_tau: float = p.get("w_tau", 0.16)
		var hum_att: float = p.get("hum_att", 0.13)
		var hum_tau: float = p.get("hum_tau", 0.28)
		var d1 := hum_f / RATE
		var d2 := hum_f * pow(2.0, 6.0 / 1200.0) / RATE
		var ph1 := 0.0
		var ph2 := r.randf()
		var ha := 1.0 - exp(-TAU * 700.0 / RATE)
		var wa := 1.0 - exp(-TAU * 2400.0 / RATE)
		var lo := 0.0
		var bp := 0.0
		var w1 := 0.0
		var w2 := 0.0
		var w3 := 0.0
		var w4 := 0.0
		var h1 := 0.0
		var h2 := 0.0
		var fq := 0.0
		var ew := 0.0
		var eh := 0.0
		for i in n:
			if (i & (BLK - 1)) == 0:
				# control rate: sweep + envelopes per 32 samples
				if (i & 1023) == 0 and _over():
					await _next_slice()
				var t := float(i) / RATE
				var fc := 0.0
				if t < peak_t:
					var u := t / peak_t
					fc = 350.0 + (f_top - 350.0) * u * u
					ew = sin(u * PI * 0.5)
					ew *= ew
				else:
					var v := t - peak_t
					fc = 300.0 + (f_top - 300.0) * exp(-v / 0.2)
					ew = exp(-v / w_tau)
				fq = 2.0 * sin(PI * fc / RATE)
				if t < hum_att:
					eh = sin(t / hum_att * PI * 0.5)
					eh *= eh
				else:
					eh = exp(-(t - hum_att) / hum_tau)
				ew *= m_w
				eh *= m_h
			var smp := 0.0
			if m_w > 0.0:
				var nz := r.randf() * 2.0 - 1.0
				lo += fq * bp
				var hi := nz - lo - 1.2 * bp
				bp += fq * hi
				w1 += (bp * ew - w1) * wa
				w2 += (w1 - w2) * wa
				w3 += (w2 - w3) * wa
				w4 += (w3 - w4) * wa
				smp = w4
			if m_h > 0.0:
				ph1 += d1
				if ph1 >= 1.0: ph1 -= 1.0
				ph2 += d2
				if ph2 >= 1.0: ph2 -= 1.0
				h1 += ((ph1 * 2.0 - 1.0) + (ph2 * 2.0 - 1.0) * 0.6 - h1) * ha
				h2 += (h1 - h2) * ha
				smp += h2 * eh
			out[i] = smp
	# sparkle pings (own loops; each rings ~0.5 s)
	for pg in p.get("pings", []):
		var i0 := int(float(pg[0]) * RATE)
		var inc := TAU * SFX_PING_BASE * pow(2.0, float(pg[1]) / 12.0) / RATE
		var dk := exp(-1.0 / (0.22 * RATE))
		var e: float = pg[2]
		var att := int(0.004 * RATE)
		for k in mini(n - i0, int(0.55 * RATE)):
			if (k & 1023) == 0 and _over():
				await _next_slice()
			out[i0 + k] += sin(inc * k) * e * minf(float(k) / att, 1.0)
			e *= dk
	var fade_n := mini(int(0.25 * RATE), n / 2)
	for i in fade_n:
		out[n - fade_n + i] *= 1.0 - float(i) / fade_n
	return out

## Interleaved float stereo -> AudioStreamWAV (16-bit). mode 0 stereo, 1 mirrored (L/R swapped,
## 1-sample offset = inaudible), 2 mono (echo copy). On the start screen the conversion runs in
## the engine (fast, one call); while flying it is done in small GDScript slices (no hitches).
func _wav_from(inter: PackedFloat32Array, mode: int) -> AudioStreamWAV:
	var frames := inter.size() / 2
	if not _drone_on:
		var body := inter.to_byte_array()
		if mode == 1:
			body = body.slice(4)
			body.append_array(PackedByteArray([0, 0, 0, 0]))
		var h := PackedByteArray()
		h.resize(44)
		h.encode_u32(0, 0x46464952)
		h.encode_u32(4, 36 + body.size())
		h.encode_u32(8, 0x45564157)
		h.encode_u32(12, 0x20746d66)
		h.encode_u32(16, 16)
		h.encode_u16(20, 3)          # IEEE float
		h.encode_u16(22, 2)
		h.encode_u32(24, RV_OUT_RATE)
		h.encode_u32(28, RV_OUT_RATE * 8)
		h.encode_u16(32, 8)
		h.encode_u16(34, 32)
		h.encode_u32(36, 0x61746164)
		h.encode_u32(40, body.size())
		h.append_array(body)
		var w := AudioStreamWAV.load_from_buffer(h, {"force/mono": mode == 2})
		if _over():
			await _next_slice()
		return w
	var data := PackedByteArray()
	data.resize(frames * (2 if mode == 2 else 4))
	for i in frames:
		if (i & 2047) == 0 and _over():
			await _next_slice()
		var l := inter[2 * i]
		var r := inter[2 * i + 1]
		if mode == 2:
			data.encode_s16(i * 2, clampi(int((l + r) * 0.5 * 32767.0), -32767, 32767))
		else:
			if mode == 1:
				var t := l
				l = r
				r = t
			data.encode_s16(i * 4, clampi(int(l * 32767.0), -32767, 32767))
			data.encode_s16(i * 4 + 2, clampi(int(r * 32767.0), -32767, 32767))
	var ws := AudioStreamWAV.new()
	ws.format = AudioStreamWAV.FORMAT_16_BITS
	ws.mix_rate = RV_OUT_RATE
	ws.stereo = mode != 2
	ws.data = data
	return ws

# ---------------------------------------------------------------- synthesis

static func _weight(f: float, lp: float) -> float:
	# 2-pole low-pass bell magnitude * first-order high shelf (-4 dB above SHELF_F)
	var lpm := 1.0 / sqrt(1.0 + pow(f / lp, 4.0))
	var g := pow(10.0, SHELF_DB / 20.0)
	var sh := sqrt((SHELF_F * SHELF_F + g * g * f * f) / (SHELF_F * SHELF_F + f * f))
	return lpm * sh

## Additive voice: per partial a control-rate envelope (dry + baked reverb tail), then sines.
func _synth(spec: Dictionary, cents: float, lp_scale: float, seed_: int) -> PackedFloat32Array:
	var job := _plan(spec, cents, lp_scale, seed_)
	_run(job, 1 << 40)
	return job["out"]

## Plans a buffer: envelopes per partial (cheap, control rate) + the oscillator tasks to run.
func _plan(spec: Dictionary, cents: float, lp_scale: float, seed_: int) -> Dictionary:
	var base: float = spec["base"]
	var n := int(float(spec["len"]) * RATE)
	var nb := n / BLK + 2
	var att: float = spec["attack"]
	var clk: float = spec["click"]
	var dec: float = spec["decay"]
	var lp: float = float(spec["lp"]) * lp_scale
	var fade_t := 0.4
	var dur: float = spec["len"]
	# shared onset/decay envelope at control rate
	var env := PackedFloat32Array()
	env.resize(nb)
	for b in nb:
		var t := float(b * BLK) / RATE
		var bloom := 0.5 - 0.5 * cos(PI * minf(t / att, 1.0))
		var tr := 0.0
		if clk > 0.0:   # tiny soft transient at -12 dB, then the slow bloom takes over
			tr = 0.25 * (0.5 - 0.5 * cos(PI * minf(t / clk, 1.0))) * exp(-maxf(t - clk, 0.0) / 0.04)
		var e := minf(bloom + tr, 1.0) * exp(-dec * t)
		if t > dur - fade_t:
			e *= 0.5 + 0.5 * cos(PI * minf((t - (dur - fade_t)) / fade_t, 1.0))
		env[b] = e
	var out := PackedFloat32Array()
	out.resize(n)
	var bt := float(BLK) / RATE
	var parts: Array = spec["partials"]
	var tasks: Array = []
	for pi_ in parts.size():
		var pr: Array = parts[pi_]
		var f := base * float(pr[0])
		var amp := float(pr[1]) * _weight(f, lp) * 0.5
		var xd: float = pr[2]
		var a := PackedFloat32Array()
		a.resize(nb)
		for b in nb:
			a[b] = amp * env[b] * exp(-xd * b * bt)
		var oscs: Array = []
		if pr[0] == 1.0 and cents > 0.0:
			# unequal pair, starting in phase: gentle ~1-2 Hz beating (dips about -6 dB), full onset
			oscs = [[f * pow(2.0, -cents / 1200.0), DETUNE_MIX], [f * pow(2.0, cents / 1200.0), 1.0 - DETUNE_MIX]]
		else:
			oscs = [[f, 1.0]]
		for oi in oscs.size():
			var aa := a
			if oscs[oi][1] != 1.0:
				aa = PackedFloat32Array(a)
				for b in nb:
					aa[b] *= oscs[oi][1]
			tasks.append([TAU * float(oscs[oi][0]) / RATE, float(seed_) * 0.71 * (pi_ + 1), aa])
	return {"n": n, "out": out, "tasks": tasks, "ti": 0, "b": 0}

## Runs oscillator tasks until done (true) or the time budget (usec) is used up (false).
func _run(job: Dictionary, budget_usec: int) -> bool:
	var t0 := Time.get_ticks_usec()
	var out: PackedFloat32Array = job["out"]
	var n: int = job["n"]
	var tasks: Array = job["tasks"]
	while job["ti"] < tasks.size():
		var tk: Array = tasks[job["ti"]]
		var inc: float = tk[0]
		var ph: float = tk[1]
		var a: PackedFloat32Array = tk[2]
		var b: int = job["b"]
		var nb := a.size() - 1
		while b < nb:
			var i := b * BLK
			if i >= n:
				b = nb
				break
			var a0 := a[b]
			var da := (a[b + 1] - a0) / BLK
			var e := mini(i + BLK, n)
			while i < e:
				out[i] += sin(ph + inc * i) * a0
				a0 += da
				i += 1
			b += 1
			if (b & 63) == 0 and Time.get_ticks_usec() - t0 > budget_usec:
				job["b"] = b
				job["out"] = out
				return false
		job["ti"] += 1
		job["b"] = 0
	job["out"] = out
	return true

static func _peak(b: PackedFloat32Array) -> float:
	var m := 0.0001
	for x in b:
		m = maxf(m, absf(x))
	return m

## 2-pole (two cascaded one-pole) low-pass, used for the darker echo copies
static func _lowpass2(src: PackedFloat32Array, fc: float) -> PackedFloat32Array:
	var a := 1.0 - exp(-TAU * fc / RATE)
	var out := PackedFloat32Array()
	out.resize(src.size())
	var y1 := 0.0
	var y2 := 0.0
	for i in src.size():
		y1 += (src[i] - y1) * a
		y2 += (y1 - y2) * a
		out[i] = y2
	return out

func _make_loop(parts: Array) -> AudioStreamWAV:
	var n := 2 * RATE
	var buf := PackedFloat32Array()
	buf.resize(n)
	for j in parts.size():
		var inc: float = TAU * float(parts[j][0]) / RATE
		var am: float = parts[j][1]
		for i in n:
			buf[i] += sin(inc * i + j * 1.3) * am
	return _to_wav(buf, PEAK / _peak(buf), true)

func _to_wav(buf: PackedFloat32Array, gain: float, loop: bool) -> AudioStreamWAV:
	var n := buf.size()
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, clampi(int(buf[i] * gain * 32767.0), -32767, 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w
