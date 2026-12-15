extends Node3D
class_name HoldShip
## FREE ROAM (2026-11-22, Daniel: "make it feel more like free roaming").
## The ship now really flies through an open, bounded sky: it always cruises forward and you
## turn it. Touch / mouse = the same "floating joystick anywhere" as v2: put your thumb down
## anywhere and slide. Slide left/right = turn left/right, slide up/down = climb/dive, further =
## turns faster. Let go = the turn eases out and the nose drifts back to level (calm, floaty).
## Keyboard (PC bonus): arrows or WASD.
## Soft boundary: near the edge of the play area the ship is turned back toward the middle
## gently (no wall, no crash). main.gd calls step(delta) once per frame (smooth camera).

## THE one steering tuning knob (same meaning as v2). 1.0 relaxed, 1.6 default, 2.5 twitchy.
const STEER_SENSITIVITY := 1.6
const FULL_DEFLECT_FRAC := 0.17    ## fraction of the screen's short side slid for full turn (at 1.0)
const DEADZONE := 0.04

const CRUISE_SPEED := 34.0         ## m/s (~120 km/h): calm, floaty cruise
const MAX_YAW_RATE := 1.1          ## rad/s turn rate at full slide
const MAX_PITCH_RATE := 0.8        ## rad/s climb/dive rate at full slide
const PITCH_LIMIT := 1.1           ## rad (~63 deg) max nose up/down
const YAW_ACCEL := 5.0             ## rad/s^2: turn rate follows the thumb fast (full turn in ~0.22 s, like v2)
const PITCH_ACCEL := 3.6           ## rad/s^2: same for climb / dive
const RELEASE_DAMP := 4.0          ## 1/s: how quickly the turn stops after you let go (v2 value)
const LEVEL_RATE := 0.6            ## 1/s nose eases back to level when you are not climbing/diving
const BANK_AMOUNT := 0.55          ## rad roll at full turn (visual only)

## play area: a flat disc (radius) with a height range; soft zone starts SOFT_* inside it
@export var area_radius := 520.0
@export var area_soft := 400.0
@export var area_height := 150.0
@export var height_soft := 105.0
@export var ship_profile_id: String = "default" ## growth stub

var velocity := Vector3.ZERO
var speed := CRUISE_SPEED
var holding := false
var steer := Vector2.ZERO
var yaw := 0.0
var pitch := 0.0
var yaw_rate := 0.0
var pitch_rate := 0.0
var bank := 0.0
var flight_basis := Basis.IDENTITY   ## heading without the visual bank
var turning_back := false            ## soft boundary is steering (HUD hint)
var enabled := false
var autopilot_yaw := 0.0             ## start screen: slow circle
var assist := Vector2.ZERO           ## gentle aim help toward a ring right ahead (yaw, pitch rad/s), set by main.gd
var ui_blocker: Callable
var sim_stick = null                 ## headless sim tool only (build-freeroam/tools/sim.gd): forced stick
var _anchor := Vector2.ZERO
var _pointer := Vector2.ZERO
var _touch_index := -1
var _idle_t := 0.0
var assist_used := 0.0               ## yaw help actually applied this frame (0 while a finger is down; test hook)

func _ready() -> void:
	add_to_group("player")

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if ui_blocker.is_valid() and ui_blocker.call(event.position):
				return
			if _touch_index == -1:
				_touch_index = event.index
				holding = true
				_anchor = event.position
				_pointer = event.position
		elif event.index == _touch_index:
			_release()
	elif event is InputEventScreenDrag:
		if event.index == _touch_index:
			_pointer = event.position

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release()

func _release() -> void:
	holding = false
	_touch_index = -1

func _full_deflect_px() -> float:
	var size := get_viewport().get_visible_rect().size
	return maxf(minf(size.x, size.y) * FULL_DEFLECT_FRAC / STEER_SENSITIVITY, 18.0)

func _read_stick() -> Vector2:
	var s := Vector2.ZERO
	if holding:
		var full := _full_deflect_px()
		var d := _pointer - _anchor
		if d.length() > full:
			_anchor = _pointer - d.normalized() * full
			d = _pointer - _anchor
		s = d / full
		s.y = -s.y
		var l := s.length()
		if l < DEADZONE:
			s = Vector2.ZERO
		else:
			var k := (l - DEADZONE) / (1.0 - DEADZONE)
			k = clampf(k * 0.45 + k * k * 0.55, 0.0, 1.0)
			s = s / l * k
	var kb := Vector2(
		float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D))
			- float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W))
			- float(Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S)))
	if kb != Vector2.ZERO:
		s += kb.normalized()
	return s.limit_length(1.0)

func forward() -> Vector3:
	return flight_basis * Vector3.FORWARD

## place the ship (start of a flight)
func place(pos: Vector3, yaw_: float) -> void:
	position = pos
	yaw = yaw_
	pitch = 0.0
	yaw_rate = 0.0
	pitch_rate = 0.0
	bank = 0.0
	speed = CRUISE_SPEED
	_apply(0.0)

static func yaw_to(d: Vector3) -> float:
	return atan2(-d.x, -d.z)

func step(delta: float) -> void:
	steer = _read_stick() if enabled else Vector2.ZERO
	if enabled and sim_stick != null:
		steer = sim_stick
	# 2026-12-15 steering made 1:1 with the thumb (Mr. Zyndo feedback), same model as v2:
	# stick -> TARGET turn rate; the rate follows it with a fast fixed acceleration
	# (v2: 152 m/s^2 for 34 m/s = full speed in 0.22 s), 1.8x harder when you reverse.
	# Nothing else pushes the nose while a finger is down (no auto-level, no aim help).
	var touching := holding or steer != Vector2.ZERO
	if touching:
		_idle_t = 0.0
	else:
		_idle_t += delta
	var tgt_yaw := -steer.x * MAX_YAW_RATE
	var tgt_pitch := steer.y * MAX_PITCH_RATE
	if not enabled:
		tgt_yaw = autopilot_yaw
	assist_used = 0.0
	var calm := clampf(_idle_t - 0.35, 0.0, 1.0)   # only after you let go (v2: same 0.35 s wait)
	if enabled and not touching:
		tgt_pitch = -pitch * LEVEL_RATE * 2.0 * calm    # nose eases back to level after release
		tgt_yaw += assist.x * calm                      # gentle ring help after release only
		assist_used = assist.x * calm
		tgt_pitch += assist.y * calm
	# ---- soft boundary: gently turn back toward the middle (never a wall)
	turning_back = false
	var flat := Vector2(position.x, position.z)
	var r := flat.length()
	if r > area_soft:
		var k := clampf((r - area_soft) / (area_radius - area_soft), 0.0, 1.0)
		var want := yaw_to(Vector3(-position.x, 0.0, -position.z))
		var e := wrapf(want - yaw, -PI, PI)
		var outward := Vector2(forward().x, forward().z).dot(flat / r) > -0.2
		if outward:
			var home := clampf(e * 1.4, -1.0, 1.0) * MAX_YAW_RATE * 0.9
			tgt_yaw = lerpf(tgt_yaw, home, smoothstep(0.0, 1.0, k))
			turning_back = k > 0.08
	if absf(position.y) > height_soft:
		var kh := clampf((absf(position.y) - height_soft) / (area_height - height_soft), 0.0, 1.0)
		if signf(forward().y) == signf(position.y) or absf(pitch) < 0.05:
			var back := -signf(position.y) * 0.35 - pitch   # aim slightly back toward the middle height
			tgt_pitch = lerpf(tgt_pitch, clampf(back * 2.0, -1.0, 1.0) * MAX_PITCH_RATE, kh)
			turning_back = turning_back or kh > 0.15
	if steer != Vector2.ZERO or not enabled:
		var ay := YAW_ACCEL * (1.8 if signf(tgt_yaw) != signf(yaw_rate) and yaw_rate != 0.0 else 1.0)
		var ap := PITCH_ACCEL * (1.8 if signf(tgt_pitch) != signf(pitch_rate) and pitch_rate != 0.0 else 1.0)
		yaw_rate = move_toward(yaw_rate, tgt_yaw, ay * delta)
		pitch_rate = move_toward(pitch_rate, tgt_pitch, ap * delta)
	else:
		# finger up (or resting in the dead zone): coast to a stop like v2 (damp 4/s, frame-rate independent)
		var damp := 1.0 - exp(-RELEASE_DAMP * delta)
		yaw_rate = lerpf(yaw_rate, tgt_yaw, damp)
		pitch_rate = lerpf(pitch_rate, tgt_pitch, damp)
	yaw = wrapf(yaw + yaw_rate * delta, -PI, PI)
	pitch = clampf(pitch + pitch_rate * delta, -PITCH_LIMIT, PITCH_LIMIT)
	if absf(pitch) >= PITCH_LIMIT and signf(pitch_rate) == signf(pitch):
		pitch_rate = 0.0
	speed = move_toward(speed, CRUISE_SPEED, delta * 8.0)
	_apply(delta)

func _apply(delta: float) -> void:
	flight_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	velocity = flight_basis * Vector3(0, 0, -speed)
	position += velocity * delta
	# hard safety net (the soft zone normally turns you long before this)
	var flat := Vector2(position.x, position.z)
	if flat.length() > area_radius + 40.0:
		flat = flat.normalized() * (area_radius + 40.0)
		position.x = flat.x
		position.z = flat.y
	position.y = clampf(position.y, -area_height - 30.0, area_height + 30.0)
	var t := 1.0 - exp(-5.0 * delta) if delta > 0.0 else 1.0
	bank = lerpf(bank, yaw_rate / MAX_YAW_RATE * BANK_AMOUNT, t)
	basis = flight_basis * Basis(Vector3.BACK, bank) * Basis(Vector3.RIGHT, pitch_rate / MAX_PITCH_RATE * 0.12)
