extends Node3D
## Hold Course - FREE ROAM proof slice (2026-11-22, Daniel: "duplicate and create separate new
## version with your 4 suggestions"). Duplicated from v2 (../game/, untouched).
##  1. Open sky: the ship really flies through one bounded open area; slide to turn / climb.
##  2. ~20 portals scattered in loose clusters + gentle drifting paths, soft glows mark them from
##     far away and a small edge arrow points to the nearest one when it is off screen.
##  3. Landmarks: a nebula (magenta), a floating ring field (amber) and a quiet dark zone
##     (deep indigo), each with its own colour mood.
##  4. No fail state: missing a ring costs nothing; the edge of the area turns you back gently.
## Portal tones / pass-through SFX are the v2 ones, unchanged.

const SAVE_PATH := "user://hold_course_freeroam.cfg"   ## separate from v2's save
const OBSTACLES_ENABLED := false
const DUST_COUNT := 150           ## space dust around the ship (one MultiMesh draw): shows motion
const DUST_BOX := 70.0            ## metres: dust lives in a box around the ship and wraps
const STAR_COUNT := 900
const PORTAL_RADIUS := 5.0        ## bigger than v2 (3.5): aiming in open 3D is harder
const PORTAL_HIT_RADIUS := 5.0
const PORTAL_POINTS := 100
const COMBO_MAX := 8
const COMBO_WINDOW := 10.0        ## s: fly the next ring within this to keep the combo (no penalty)
const PORTAL_REST := 25.0         ## s a flown ring rests (dim) before it glows again
const PORTAL_RELIGHT := 2.0       ## s fade back in
const BEACON_FROM := 40.0         ## m: beyond this a soft glow marks every glowing ring
const RING_FADE_FAR := 430.0      ## m: rings fade out past this (the beacon glow stays)
const DRIFT_AMP := 11.0           ## m: drifting rings wander this far
## chase camera heading follow (1/s). v2's camera had none; 5 made the view lag the thumb, now nearly rigid.
const CAM_FOLLOW := 18.0
const AIM_ASSIST := 0.45          ## gentle pull toward a ring that is close and roughly ahead (0 = off)
const AIM_ASSIST_RANGE := 70.0    ## m
const AIM_ASSIST_CONE := 0.6      ## rad (~35 deg) off the nose
const START_POS := Vector3(0, 0, 120)
## Per-zone sound mood (drone level/brightness + wind shift, reuses v2 sounds only).
## OFF until Daniel OKs the preview clip (studio rule: preview before any sound change goes live).
const ZONE_SOUND_MOOD := true
const PORTAL_COLORS := [Color(0.0, 0.85, 1.0), Color(1.0, 0.06, 0.62), Color(1.0, 0.72, 0.0), Color(0.15, 1.0, 0.3)]

const LOOK_TONEMAP := Environment.TONE_MAPPER_AGX
const LOOK_EXPOSURE := 1.0
const LOOK_CONTRAST := 1.12
const LOOK_SATURATION := 1.35
const LOOK_GLOW := true
const LOOK_GLOW_INTENSITY := 0.9
const LOOK_GLOW_THRESHOLD := 0.75
const AUTO_QUALITY := true
const AUTO_Q_MIN_FPS := 42.0
const SUN_DIR := Vector3(-0.42, 0.5, -0.76)
const AMBIENT := Color(0.05, 0.07, 0.14)

const VIEW_TRANSITION := 0.7
const VIEW_SWAP_AT := 0.86
const CHASE_OFFSET := Vector3(0, 1.45, 4.8)
const HEAD_OFFSET := Vector3(0, 0.12, 0.05)
const COCKPIT_FOV_ADD := 6.0
const COCKPIT_SHAKE := 0.45

## Landmark zones. Mood: screen tint (rgb + alpha), ambient light, star brightness, image
## brightness/saturation, dust colour, and (only if ZONE_SOUND_MOOD) drone body/overtone + wind dB.
const ZONES := [
	{"id": "nebula", "name": "NEBULA", "c": Vector3(-260, 35, -165), "r": 150.0,
		"tint": Color(0.5, 0.0, 0.55, 0.07), "amb": Color(0.16, 0.04, 0.18), "stars": 0.75, "bright": 1.0, "sat": 1.5,
		"dust": Color(1.0, 0.45, 0.95), "body_db": 1.5, "over_db": 2.5, "wind_db": 0.0},
	{"id": "rings", "name": "RING FIELD", "c": Vector3(250, -5, -220), "r": 130.0,
		"tint": Color(0.55, 0.35, 0.0, 0.05), "amb": Color(0.13, 0.09, 0.03), "stars": 1.0, "bright": 1.03, "sat": 1.4,
		"dust": Color(1.0, 0.82, 0.45), "body_db": 0.0, "over_db": 1.5, "wind_db": -2.0},
	{"id": "quiet", "name": "THE QUIET", "c": Vector3(40, 0, 285), "r": 120.0,
		"tint": Color(0.0, 0.0, 0.03, 0.28), "amb": Color(0.01, 0.012, 0.035), "stars": 0.3, "bright": 0.86, "sat": 1.15,
		"dust": Color(0.25, 0.35, 0.9), "body_db": 1.0, "over_db": -6.0, "wind_db": -9.0},
]

## The ~20 portals: loose clusters + gentle (drifting) paths. Positions in metres.
const GROUPS := [
	{"kind": "path", "pts": [Vector3(0, 2, 40), Vector3(12, 6, -30), Vector3(35, 8, -95), Vector3(70, 2, -150), Vector3(115, -6, -190)]},
	{"kind": "cluster", "pts": [Vector3(205, 8, -195), Vector3(250, -24, -250), Vector3(290, 6, -185), Vector3(235, 22, -280)]},
	{"kind": "drift", "pts": [Vector3(-215, 40, -140), Vector3(-260, 22, -200), Vector3(-310, 45, -160), Vector3(-255, 60, -110)]},
	{"kind": "drift", "pts": [Vector3(-170, 0, 40), Vector3(-130, 10, 110), Vector3(-80, -5, 170), Vector3(-30, 8, 215)]},
	{"kind": "lone", "pts": [Vector3(20, 12, 250), Vector3(85, -14, 300), Vector3(30, 20, 345)]},
]

const SH_CLOUD := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap;
uniform vec4 color : source_color = vec4(1.0);
uniform float intensity = 1.0;
uniform float rot = 0.0;
varying float vdist;
void vertex() {
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sy, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	vdist = length((VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz) / max(sx, 1.0);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float c = cos(rot); float s = sin(rot);
	vec2 q = vec2(c * p.x - s * p.y, s * p.x + c * p.y) * 0.5 + 0.5;
	vec3 t = texture(tex, q).rgb;
	float lum = max(t.r, max(t.g, t.b));
	float mask = smoothstep(1.0, 0.15, length(p));
	// fade out when the camera is inside / very near the puff (no flat-sprite pop)
	float nearf = smoothstep(0.25, 0.85, vdist);
	ALBEDO = color.rgb * lum * 1.7 * mask * nearf * intensity;
	ALPHA = 1.0;
}
"""

const SH_DECO_RING := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float energy = 1.0;
varying float vd;
void vertex() {
	vd = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
void fragment() {
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float far = 1.0 - smoothstep(260.0, 420.0, vd);
	ALBEDO = COLOR.rgb * (0.25 + 0.9 * pow(f, 4.0)) * energy * far;
	ALPHA = 1.0;
}
"""

const SH_DUST := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float energy = 1.0;
uniform vec4 tint : source_color = vec4(0.6, 0.85, 1.0, 1.0);
varying float vd;
void vertex() {
	vd = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}
void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float head = pow(UV.y, 2.0) * smoothstep(1.0, 0.92, UV.y);
	float fade = smoothstep(2.0, 6.0, vd) * (1.0 - smoothstep(22.0, 34.0, vd));
	ALBEDO = tint.rgb * COLOR.rgb * head * across * energy * fade;
	ALPHA = 1.0;
}
"""

class Portal:
	var node: Node3D
	var mats: Array[ShaderMaterial] = []
	var alphas: Array[float] = []
	var beacon: MeshInstance3D
	var beacon_mat: ShaderMaterial
	var color := Color.WHITE
	var color_i := 0
	var base := Vector3.ZERO
	var normal := Vector3.FORWARD
	var drift := 0.0
	var ph := Vector3.ZERO
	var phase := 1   ## 1 glowing, 2 burst (just flown), 4 resting (dim, relights later)
	var t := 0.0
	var fade_in := 1.0
	var side := 0.0  ## signed distance of the ship to the ring plane last frame
	var group := 0
	var idx := 0

enum State { ATTRACT, FLYING }

var state := State.ATTRACT
var ship: HoldShip
var cam: Camera3D
var speed := HoldShip.CRUISE_SPEED
var distance_m := 0.0
var best_m := 0.0
var crashes := 0
var rng := RandomNumberGenerator.new()

var dust: MultiMesh
var dust_mat: ShaderMaterial
var dust_pos: Array[Vector3] = []
var fov_base := 70.0
var fov_kick := 0.0
var shake := 0.0
var flash_rect: ColorRect
var crash_label: Label
var crash_label_t := 0.0
var dist_label: Label
var best_label: Label
var speed_label: Label
var overlay: Control
var tap_label: Label
var overlay_t := 0.0
var crash_player: AudioStreamPlayer
var wind_player: AudioStreamPlayer

var portals: Array[Portal] = []
var target: Portal = null
var _target_t := 0.0
var _last_hit: Portal = null
var _since_hit := 99.0
var score := 0
var best_score := 0
var combo := 0
var portals_hit := 0
var score_label: Label
var combo_label: Label
var pop_label: Label
var pop_t := 0.0
var combo_bump := 0.0
var tones: HoldPortalTones

var view_cockpit := false
var view_blend := 0.0
var view_inside := false
var cockpit: HoldCockpit
var ship_parts: Array[Node3D] = []
var view_btn: Panel
var view_btn_icon: Control
var view_mode_label: Label
var view_btn_bump := 0.0
var pick_chase: Panel
var pick_cockpit: Panel
var _style_on: StyleBoxFlat
var _style_off: StyleBoxFlat
var cam_q := Quaternion.IDENTITY

var sky_root: Node3D
var stars_mat: ShaderMaterial
var portal_light: DirectionalLight3D
var flares: Array[MeshInstance3D] = []
var flare_mats: Array[ShaderMaterial] = []
var plume_mat: ShaderMaterial
var _look_t := 0.0
var env_look: Environment
var _q_raised := false
var _saved_quality := 0
var quality := 0
var _q_hold := false
var _q_t := 0.0
var _q_frames := 0
var _font: FontVariation
var _vignette: TextureRect
var _font_bold: FontVariation
var _js_t := 0.0
var _best_save_t := 0.0

# free-roam world
var neb_tex: ImageTexture
var deco: MultiMesh
var deco_data: Array = []         ## [base Transform3D, axis, speed, angle]
var motes: Array[MeshInstance3D] = []
var big_glows: Array = []         ## [sprite, base intensity]: landmark glows, faded out when you are inside them
var zone_tint: ColorRect
var zone_label: Label
var zone_label_t := 0.0
var zone_w: Array[float] = [0.0, 0.0, 0.0]
var zone_now := ""
var guide: Control
var guide_dir := Vector2.ZERO
var guide_on := false
var guide_col := Color.WHITE
var mood_wind_db := 0.0
var start_pos := START_POS        ## test URL switches ?edge / ?at=nebula|rings|quiet move the start
var start_yaw := 0.0

func _ready() -> void:
	add_to_group("game")
	rng.randomize()
	_load_best()
	_build_env()
	_build_ship()
	_build_cockpit()
	_build_dust()
	_build_stars()
	_build_landmarks()
	_build_portals()
	_build_hud()
	_build_hud_free()
	_build_audio()
	get_viewport().size_changed.connect(_on_resize)
	_on_resize()
	ship.place(START_POS, 0.0)
	cam_q = ship.flight_basis.get_rotation_quaternion()
	_apply_view_ui()
	_web_setup()
	_set_quality(_saved_quality)
	_apply_debug_flags()

# ---------------------------------------------------------------- reused from v2 (unchanged unless noted)

func _apply_debug_flags() -> void:
	# perf probe switches for testing only, e.g. index.html?noglow&nonebula&s=0.75
	if not OS.has_feature("web"):
		return
	var q := str(JavaScriptBridge.eval("window.location.search || ''", true))
	if q == "":
		return
	var env: Environment = get_node("WorldEnvironment").environment if has_node("WorldEnvironment") else null
	for part in q.trim_prefix("?").split("&"):
		var kv := part.split("=")
		match kv[0]:
			"noglow":
				if env: env.glow_enabled = false
			"hq":
				_set_quality(0)
				_q_hold = true
			"noadj":
				if env: env.adjustment_enabled = false
			"notone":
				if env: env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
			"nosky":
				sky_root.visible = false
			"s":
				get_viewport().scaling_3d_scale = float(kv[1])
			"novig":
				_vignette.visible = false
			"edge":
				start_pos = Vector3(0, 0, 385)
				start_yaw = PI   # facing out, toward the soft boundary
			"at":
				for z: Dictionary in ZONES:
					if z["id"] == kv[1]:
						var zc: Vector3 = z["c"]
						start_pos = zc + Vector3(0, 0, 40)
						start_yaw = 0.0
			"noshadowtext":
				for l in find_children("*", "Label", true, false):
					l.add_theme_constant_override("shadow_outline_size", 0)
			_:
				var n := sky_root.get_node_or_null(kv[0])
				if n: n.visible = false

func _build_env() -> void:
	# key light = the distant sun you can see in the sky (warm white, from ahead / upper left)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN_DIR, Vector3.UP)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.93, 0.84)
	sun.light_specular = 1.4
	sun.shadow_enabled = false
	add_child(sun)
	# cool fill from behind the camera, very low: shows the hull's form without greying the blacks
	var fill := DirectionalLight3D.new()
	fill.basis = Basis.looking_at(Vector3(0.35, -0.55, -1.0).normalized(), Vector3.UP)
	fill.light_energy = 0.28
	fill.light_color = Color(0.45, 0.6, 1.0)
	fill.light_specular = 0.6
	add_child(fill)
	# portal light: tinted every frame with the colour of the ring you are heading for
	portal_light = DirectionalLight3D.new()
	portal_light.basis = Basis.looking_at(Vector3(0.0, -0.45, 1.0).normalized(), Vector3.UP)
	portal_light.light_energy = 0.6
	portal_light.light_color = PORTAL_COLORS[0]
	portal_light.light_specular = 1.2
	add_child(portal_light)

	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)        # true black space
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.05, 0.07, 0.14)
	env.ambient_light_energy = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = false                             # no grey wash
	env.tonemap_mode = LOOK_TONEMAP
	env.tonemap_exposure = LOOK_EXPOSURE
	env.tonemap_white = 6.0
	env.glow_enabled = LOOK_GLOW
	env.glow_intensity = LOOK_GLOW_INTENSITY
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = LOOK_GLOW_THRESHOLD
	env.glow_hdr_scale = 2.0
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = LOOK_CONTRAST
	env.adjustment_saturation = LOOK_SATURATION
	we.environment = env
	env_look = env
	add_child(we)

func _build_ship() -> void:
	ship = HoldShip.new()
	ship.name = "Ship"
	ship.scale = Vector3.ONE * 0.8
	add_child(ship)

	# hull: one faceted mesh (fuselage + swept wings + nacelles + canted fins), dark gunmetal PBR
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.075, 0.08, 0.09)
	body_mat.metallic = 0.6
	body_mat.metallic_specular = 0.55
	body_mat.roughness = 0.34
	body_mat.disable_fog = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	HoldVisuals.add_facets(st, HoldVisuals.fuselage())
	HoldVisuals.add_facets(st, HoldVisuals.wing(1.0))
	HoldVisuals.add_facets(st, HoldVisuals.wing(-1.0))
	HoldVisuals.add_facets(st, HoldVisuals.fins())
	for side in [-1.0, 1.0]:
		HoldVisuals.add_facets(st, _nacelle(Vector3(0.34 * side, -0.05, 0.0)))
	var hull := MeshInstance3D.new()
	hull.mesh = st.commit()
	hull.material_override = body_mat
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ship.add_child(hull)
	ship_parts.append(hull)

	# glossy smoked canopy: the cockpit the camera flies into
	var canopy := MeshInstance3D.new()
	var cm := SphereMesh.new()
	cm.radius = 0.5
	cm.height = 1.0
	cm.radial_segments = 14
	cm.rings = 7
	canopy.mesh = cm
	canopy.scale = Vector3(0.2, 0.13, 0.55)
	canopy.position = Vector3(0, 0.12, -0.08)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.01, 0.03, 0.05)
	glass.metallic = 0.9
	glass.roughness = 0.06
	glass.emission_enabled = true
	glass.emission = Color(0.0, 0.1, 0.14)
	glass.rim_enabled = true
	glass.rim = 0.6
	glass.rim_tint = 0.2
	glass.disable_fog = true
	canopy.material_override = glass
	ship.add_child(canopy)
	ship_parts.append(canopy)

	# neon trim lines: wing leading edges, side chines, fin tops (one unshaded mesh, HDR so it blooms)
	var tr := PackedVector3Array()
	for s in [-1.0, 1.0]:
		HoldVisuals.line_box(tr, Vector3(0.22 * s, -0.012, -0.24), Vector3(1.09 * s, -0.072, 0.49), 0.02)
		HoldVisuals.line_box(tr, Vector3(1.09 * s, -0.072, 0.49), Vector3(1.19 * s, -0.08, 0.82), 0.014)
		HoldVisuals.line_box(tr, Vector3(0.122 * s, 0.012, -0.74), Vector3(0.223 * s, 0.018, -0.24), 0.012)
		HoldVisuals.line_box(tr, Vector3(0.223 * s, 0.018, -0.24), Vector3(0.302 * s, 0.014, 0.6), 0.012)
		HoldVisuals.line_box(tr, Vector3(0.26 * s, 0.29, 0.76), Vector3(0.28 * s, 0.29, 0.9), 0.014)
	var trim := MeshInstance3D.new()
	trim.mesh = _tri_mesh(tr)
	trim.material_override = HoldVisuals.smat(HoldVisuals.SH_FLAT, {"color": Color(0.05, 0.85, 1.0), "energy": 1.6})
	trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ship.add_child(trim)
	ship_parts.append(trim)

	# engines: white-hot nozzles + tapered exhaust plumes + soft anamorphic flares
	var noz := PackedVector3Array()
	var plume := SurfaceTool.new()
	plume.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var c := Vector3(0.34 * side, -0.05, 0.62)
		for i in 10:
			var a0 := TAU * i / 10.0
			var a1 := TAU * (i + 1) / 10.0
			noz.append_array([c, c + Vector3(cos(a0), sin(a0), 0) * 0.075, c + Vector3(cos(a1), sin(a1), 0) * 0.075])
			# plume cone: nozzle ring (UV.y 0) -> point behind (UV.y 1)
			var p0 := c + Vector3(cos(a0), sin(a0), 0) * 0.075
			var p1 := c + Vector3(cos(a1), sin(a1), 0) * 0.075
			var tip := c + Vector3(0, 0, 0.9)
			for v in [[p0, 0.0], [p1, 0.0], [tip, 1.0]]:
				var vv: Vector3 = v[0]
				plume.set_normal(Vector3(vv.x - c.x, vv.y - c.y, 0.02).normalized())
				plume.set_uv(Vector2(float(i) / 10.0, v[1]))
				plume.add_vertex(vv)
		var fl := MeshInstance3D.new()
		var q := QuadMesh.new()
		fl.mesh = q
		var fm := HoldVisuals.smat(HoldVisuals.SH_SOFT, {"color": Color(0.25, 0.75, 1.0), "intensity": 1.4,
			"core_k": 40.0, "halo_k": 6.0, "halo_a": 0.35, "streak": 0.5})
		fl.material_override = fm
		fl.position = c + Vector3(0, 0, 0.04)
		fl.scale = Vector3(1.1, 0.55, 1.0)
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ship.add_child(fl)
		ship_parts.append(fl)
		flares.append(fl)
		flare_mats.append(fm)
	var nozzles := MeshInstance3D.new()
	nozzles.mesh = _tri_mesh(noz)
	nozzles.material_override = HoldVisuals.smat(HoldVisuals.SH_FLAT, {"color": Color(0.55, 0.92, 1.0), "energy": 2.2})
	ship.add_child(nozzles)
	ship_parts.append(nozzles)
	var plumes := MeshInstance3D.new()
	plumes.mesh = plume.commit()
	plume_mat = HoldVisuals.smat(HoldVisuals.SH_PLUME, {"color": Color(0.1, 0.6, 1.0), "intensity": 1.3})
	plumes.material_override = plume_mat
	plumes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ship.add_child(plumes)
	ship_parts.append(plumes)

	cam = Camera3D.new()
	cam.name = "Camera3D"
	cam.near = 0.1
	cam.far = 900.0
	cam.current = true
	add_child(cam)
	ship.ui_blocker = _ui_hit  # taps on the VIEW button never start a steering drag

func _nacelle(c: Vector3) -> PackedVector3Array:
	# octagonal engine pod along z, slightly flared at the back
	var arr := PackedVector3Array()
	var z0 := -0.15
	var z1 := 0.62
	for i in 8:
		var a0 := TAU * (i + 0.5) / 8.0
		var a1 := TAU * (i + 1.5) / 8.0
		var d0 := Vector3(cos(a0), sin(a0), 0)
		var d1 := Vector3(cos(a1), sin(a1), 0)
		HoldVisuals.quad(arr, c + d0 * 0.06 + Vector3(0, 0, z0), c + d1 * 0.06 + Vector3(0, 0, z0),
			c + d1 * 0.1 + Vector3(0, 0, z1), c + d0 * 0.1 + Vector3(0, 0, z1))
		arr.append_array([c + Vector3(0, 0, z0 - 0.08), c + d1 * 0.06 + Vector3(0, 0, z0), c + d0 * 0.06 + Vector3(0, 0, z0)])
	return HoldVisuals.orient(arr, c, true)

func _tri_mesh(tris: PackedVector3Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

func _build_cockpit() -> void:
	cockpit = HoldCockpit.new()
	cockpit.name = "Cockpit"
	cockpit.visible = false
	add_child(cockpit)

func _build_stars() -> void:
	# free roam: stars on the whole sphere (you can turn any way). Deep-space backdrop on a node that follows the camera POSITION only (not its rotation),
	# so banking rolls the sky like a real horizon-less view. Everything is generated once here.
	sky_root = Node3D.new()
	sky_root.name = "Sky"
	add_child(sky_root)
	var noise := HoldVisuals.noise_texture(rng.randi(), 128)
	# --- stars: one MultiMesh, soft round sprites, power-law brightness, real colour temperatures
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	stars_mat = HoldVisuals.smat(HoldVisuals.SH_STARS, {"energy": 1.5})
	quad.material = stars_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = STAR_COUNT
	var temps := [Color(0.62, 0.75, 1.0), Color(0.8, 0.88, 1.0), Color(1.0, 1.0, 1.0), Color(1.0, 0.92, 0.8),
		Color(1.0, 0.8, 0.55), Color(1.0, 0.62, 0.38)]
	var band_n := Vector3(0.35, 1.0, 0.15).normalized()  # a faint milky band across the view
	for i in STAR_COUNT:
		var dir: Vector3
		if i % 9 < 4:
			# band stars: close to the band's great circle
			var a := rng.randf() * TAU
			var t1 := band_n.cross(Vector3.FORWARD).normalized()
			var t2 := band_n.cross(t1)
			dir = (t1 * cos(a) + t2 * sin(a) + band_n * rng.randfn(0.0, 0.07)).normalized()
		else:
			dir = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var b := pow(rng.randf(), 3.2)
		var s := lerpf(2.0, 6.5, b) * rng.randf_range(0.85, 1.15)
		if b > 0.93:
			s *= 1.6
		var p := dir * 620.0
		var basis := Basis.looking_at(-dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).scaled(Vector3(s, s, s))
		mm.set_instance_transform(i, Transform3D(basis, p))
		var c: Color = temps[mini(int(pow(rng.randf(), 1.3) * temps.size()), temps.size() - 1)]
		mm.set_instance_color(i, c * lerpf(0.22, 1.0, b))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.extra_cull_margin = 2000.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.name = "Stars"
	sky_root.add_child(mmi)

	# --- nebula: baked once into a small texture, drawn on one quad far ahead (additive, mostly dark)
	var neb := MeshInstance3D.new()
	var nq := QuadMesh.new()
	nq.size = Vector2(1500, 1500)
	neb.mesh = nq
	var nm := StandardMaterial3D.new()
	nm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	nm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	nm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	nm.disable_fog = true
	nm.albedo_texture = HoldVisuals.nebula_texture(rng.randi())
	nm.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	neb.material_override = nm
	neb.position = Vector3(-180, 140, -720)
	neb.rotation = Vector3(0, 0, 0.6)
	neb.extra_cull_margin = 2000.0
	neb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	neb.name = "Nebula"
	sky_root.add_child(neb)

	# --- distant sun (the key light comes from here): white-hot core, soft halo, faint lens streak
	var sun := MeshInstance3D.new()
	sun.mesh = QuadMesh.new()
	sun.material_override = HoldVisuals.smat(HoldVisuals.SH_SOFT, {"color": Color(1.0, 0.9, 0.78), "intensity": 2.0,
		"core_k": 70.0, "halo_k": 5.0, "halo_a": 0.14, "streak": 0.3})
	sun.position = SUN_DIR * 600.0
	sun.scale = Vector3(200, 200, 1)
	sun.extra_cull_margin = 2000.0
	sun.name = "Sun"
	sky_root.add_child(sun)

	# --- distant gas giant for scale: lit by the same sun, thin glowing atmosphere on the limb
	var pdir := Vector3(0.78, -1.0, -1.0).normalized()
	# lit from behind / upper left -> a thin bright crescent with a glowing rim, night side near black
	var psun := (pdir * 1.25 + Vector3(-0.8, 0.8, 0.0)).normalized()
	var planet := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 48
	sm.rings = 24
	planet.mesh = sm
	planet.material_override = HoldVisuals.smat(HoldVisuals.SH_PLANET, {"noise": noise, "sun_dir": psun,
		"base_a": Color(0.02, 0.04, 0.12), "base_b": Color(0.12, 0.3, 0.5), "atmo": Color(0.1, 0.5, 1.0)})
	planet.position = pdir * 560.0
	planet.scale = Vector3.ONE * 150.0
	planet.rotation = Vector3(0.0, 0.0, 0.4)
	planet.extra_cull_margin = 2000.0
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.name = "Planet"
	sky_root.add_child(planet)
	var atmo := MeshInstance3D.new()
	atmo.mesh = sm
	atmo.material_override = HoldVisuals.smat(HoldVisuals.SH_ATMO, {"sun_dir": psun, "atmo": Color(0.1, 0.55, 1.0), "limb": 0.3})
	atmo.position = planet.position
	atmo.scale = Vector3.ONE * 150.0 * 1.045
	atmo.extra_cull_margin = 2000.0
	atmo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	atmo.name = "Atmo"
	sky_root.add_child(atmo)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# v2: sleek HUD type = Rajdhani (SIL Open Font License, assets/fonts/OFL.txt), slightly tracked
	var th := Theme.new()
	_font = FontVariation.new()
	_font.base_font = load("res://assets/fonts/Rajdhani-SemiBold.ttf")
	_font.spacing_glyph = 2
	_font_bold = FontVariation.new()
	_font_bold.base_font = load("res://assets/fonts/Rajdhani-Bold.ttf")
	_font_bold.spacing_glyph = 3
	th.default_font = _font
	root.theme = th
	layer.add_child(root)

	# subtle vignette: pulls the eye to the centre and deepens the blacks at the edges
	var vig := TextureRect.new()
	var gt := GradientTexture2D.new()
	gt.width = 128
	gt.height = 256
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.08, 1.08)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0))
	g.set_color(1, Color(0, 0, 0, 0.6))
	g.add_point(0.55, Color(0, 0, 0, 0.0))
	gt.gradient = g
	vig.texture = gt
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vig)
	_vignette = vig

	flash_rect = ColorRect.new()
	flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash_rect.color = Color(1, 0.55, 0.3, 0.0)
	flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash_rect)

	score_label = _label(root, 84, HORIZONTAL_ALIGNMENT_CENTER)
	score_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	score_label.offset_left = -300
	score_label.offset_right = 300
	score_label.offset_top = 48
	score_label.add_theme_color_override("font_color", Color(0.92, 1.0, 1.0))
	score_label.add_theme_font_override("font", _font_bold)
	combo_label = _label(root, 40, HORIZONTAL_ALIGNMENT_CENTER)
	combo_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	combo_label.offset_left = -300
	combo_label.offset_right = 300
	combo_label.offset_top = 150
	combo_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.1))
	combo_label.add_theme_color_override("font_shadow_color", Color(1.0, 0.6, 0.0, 0.3))
	combo_label.pivot_offset = Vector2(300, 25)
	best_label = _label(root, 30, HORIZONTAL_ALIGNMENT_CENTER)
	best_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	best_label.offset_left = -300
	best_label.offset_right = 300
	best_label.offset_top = 204
	best_label.modulate = Color(0.8, 0.9, 1.0, 0.6)
	pop_label = _label(root, 64, HORIZONTAL_ALIGNMENT_CENTER)
	pop_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	pop_label.offset_left = -300
	pop_label.offset_right = 300
	pop_label.offset_top = -260
	pop_label.offset_bottom = -180
	pop_label.modulate = Color(1, 1, 1, 0)
	pop_label.add_theme_font_override("font", _font_bold)
	dist_label = _label(root, 30, HORIZONTAL_ALIGNMENT_CENTER)
	dist_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	dist_label.offset_left = -300
	dist_label.offset_right = 300
	dist_label.offset_top = -160
	dist_label.offset_bottom = -112
	dist_label.modulate = Color(0.85, 0.92, 1.0, 0.7)
	speed_label = _label(root, 30, HORIZONTAL_ALIGNMENT_CENTER)
	speed_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	speed_label.offset_left = -300
	speed_label.offset_right = 300
	speed_label.offset_top = -110
	speed_label.offset_bottom = -60
	speed_label.modulate = Color(0.45, 0.9, 1.0, 0.85)

	crash_label = _label(root, 56, HORIZONTAL_ALIGNMENT_CENTER)
	crash_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crash_label.offset_left = -340
	crash_label.offset_right = 340
	crash_label.offset_top = -160
	crash_label.offset_bottom = -40
	crash_label.modulate = Color(1, 1, 1, 0)
	crash_label.visible = OBSTACLES_ENABLED # no crashes in pure-flying mode

	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(overlay)
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	var title := _label(overlay, 84, HORIZONTAL_ALIGNMENT_CENTER)
	title.text = "HOLD COURSE"
	title.add_theme_font_override("font", _font_bold)
	title.add_theme_color_override("font_color", Color(0.95, 1.0, 1.0))
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.offset_left = -360
	title.offset_right = 360
	title.offset_top = -170
	title.offset_bottom = -60
	tap_label = _label(overlay, 56, HORIZONTAL_ALIGNMENT_CENTER)
	tap_label.text = "TAP TO FLY"
	tap_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	tap_label.offset_left = -360
	tap_label.offset_right = 360
	tap_label.offset_top = 10
	tap_label.offset_bottom = 90
	tap_label.add_theme_color_override("font_color", Color(0.55, 0.9, 1.0))
	var how := _label(overlay, 30, HORIZONTAL_ALIGNMENT_CENTER)
	how.text = "Slide anywhere to turn, climb and dive\nFly through any ring - there is no wrong way"
	how.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	how.offset_left = -360
	how.offset_right = 360
	how.offset_top = 100
	how.offset_bottom = 200
	how.modulate = Color(1, 1, 1, 0.75)

	# camera picker on the start screen (tapping it chooses the view, it does not start the flight)
	var cam_title := _label(overlay, 26, HORIZONTAL_ALIGNMENT_CENTER)
	cam_title.text = "CAMERA"
	cam_title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	cam_title.offset_left = -200
	cam_title.offset_right = 200
	cam_title.offset_top = 215
	cam_title.offset_bottom = 250
	cam_title.modulate = Color(0.7, 0.9, 1.0, 0.8)
	_style_on = _pill_style(true)
	_style_off = _pill_style(false)
	pick_chase = _pill(overlay, "CHASE", -260, -14)
	pick_cockpit = _pill(overlay, "COCKPIT", 14, 260)

	# VIEW button, top-right, always available (start screen and in flight)
	view_btn = Panel.new()
	view_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vs := StyleBoxFlat.new()
	vs.bg_color = Color(0.0, 0.02, 0.04, 0.45)
	vs.border_color = Color(0.0, 0.85, 1.0, 0.75)
	vs.set_border_width_all(2)
	vs.set_corner_radius_all(26)
	vs.shadow_color = Color(0.0, 0.8, 1.0, 0.18)
	vs.shadow_size = 10
	vs.anti_aliasing = true
	view_btn.add_theme_stylebox_override("panel", vs)
	view_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	view_btn.offset_left = -152
	view_btn.offset_right = -28
	view_btn.offset_top = 36
	view_btn.offset_bottom = 152
	view_btn.pivot_offset = Vector2(62, 58)
	root.add_child(view_btn)
	view_btn_icon = Control.new()
	view_btn_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view_btn_icon.position = Vector2(0, 8)
	view_btn_icon.size = Vector2(124, 62)
	view_btn_icon.draw.connect(_draw_view_icon)
	view_btn.add_child(view_btn_icon)
	var vl := _label(view_btn, 28, HORIZONTAL_ALIGNMENT_CENTER)
	vl.text = "VIEW"
	vl.position = Vector2(0, 66)
	vl.size = Vector2(124, 40)
	vl.add_theme_color_override("font_color", Color(0.75, 1.0, 1.0))
	view_mode_label = _label(root, 22, HORIZONTAL_ALIGNMENT_CENTER)
	view_mode_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	view_mode_label.offset_left = -172
	view_mode_label.offset_right = -8
	view_mode_label.offset_top = 156
	view_mode_label.offset_bottom = 186
	view_mode_label.modulate = Color(0.7, 0.95, 1.0, 0.8)

func _pill_style(on: bool) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.0, 0.55, 0.75, 0.25) if on else Color(0.0, 0.02, 0.05, 0.45)
	st.border_color = Color(0.0, 0.9, 1.0, 1.0) if on else Color(0.55, 0.7, 0.85, 0.35)
	st.set_border_width_all(3 if on else 2)
	st.set_corner_radius_all(45)
	if on:
		st.shadow_color = Color(0.0, 0.85, 1.0, 0.25)
		st.shadow_size = 14
	st.anti_aliasing = true
	return st

func _pill(parent: Control, text: String, left: float, right: float) -> Panel:
	var p := Panel.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = left
	p.offset_right = right
	p.offset_top = 255
	p.offset_bottom = 345
	parent.add_child(p)
	var l := _label(p, 36, HORIZONTAL_ALIGNMENT_CENTER)
	l.text = text
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return p

func _draw_view_icon() -> void:
	# simple neon eye: almond outline + iris + pupil
	var c := view_btn_icon.size * 0.5 + Vector2(0, 4)
	var col := Color(0.2, 0.92, 1.0)
	var pts := PackedVector2Array()
	for i in 17:
		var t := float(i) / 16.0
		pts.append(c + Vector2(lerpf(-34, 34, t), -sin(t * PI) * 19.0))
	for i in range(1, 17):
		var t := 1.0 - float(i) / 16.0
		pts.append(c + Vector2(lerpf(-34, 34, t), sin(t * PI) * 19.0))
	view_btn_icon.draw_polyline(pts, col, 2.5, true)
	view_btn_icon.draw_circle(c, 10.0, col)
	view_btn_icon.draw_circle(c, 4.5, Color(0.0, 0.02, 0.04))

func _label(parent: Control, size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	# thin dark outline keeps it readable over bright rings; a soft cyan shadow = subtle glow
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	l.add_theme_constant_override("outline_size", maxi(3, size / 14))
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.75, 1.0, 0.22))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.add_theme_constant_override("shadow_outline_size", maxi(6, size / 5))
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _build_audio() -> void:
	if OBSTACLES_ENABLED:
		crash_player = AudioStreamPlayer.new()
		crash_player.stream = _make_noise_wav(0.6, true)
		crash_player.volume_db = -4.0
		add_child(crash_player)
	tones = HoldPortalTones.new()   # synthesizes its buffers once, here at startup
	add_child(tones)
	wind_player = AudioStreamPlayer.new()
	wind_player.stream = _make_noise_wav(2.0, false)
	wind_player.volume_db = -24.0   # softer rush so the tones + drone stay in front
	add_child(wind_player)

func _make_noise_wav(seconds: float, burst: bool) -> AudioStreamWAV:
	# Cheap procedural sound: low-passed noise. Burst = decaying crash, else a looped rush.
	var rate := 22050
	var n := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var lp := 0.0
	var lp2 := 0.0
	var hp := 0.0
	for i in n:
		var t := float(i) / n
		var white := rng.randf_range(-1.0, 1.0)
		var a := 0.08 if not burst else 0.35 * (1.0 - t)
		lp += (white - lp) * a
		lp2 += (lp - lp2) * 0.3
		hp += (lp2 - hp) * 0.017   # v2: high-pass ~60 Hz (no sub rumble)
		var env := 1.0
		if burst:
			env = pow(1.0 - t, 2.0)
		else:
			# fade the loop edges so it loops without a click
			env = minf(1.0, minf(t * 20.0, (1.0 - t) * 20.0)) * 0.6 + 0.4
		var s := clampi(int((lp2 - hp) * env * 3.2 * 32767.0), -32767, 32767)
		data.encode_s16(i * 2, s)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	if not burst:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	return w

func _on_resize() -> void:
	var size := get_viewport().get_visible_rect().size
	# Keep ~70 degrees across the SHORT side so portrait and landscape both look right.
	if size.x < size.y:
		cam.keep_aspect = Camera3D.KEEP_WIDTH
	else:
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
	fov_base = 70.0
	# cockpit is laid out in screen terms, so rebuild it for the new aspect
	var t := tan(deg_to_rad(fov_base + COCKPIT_FOV_ADD) * 0.5)
	if size.x < size.y:
		cockpit.layout(t, t * size.y / size.x)
	else:
		cockpit.layout(t * size.x / size.y, t)

func _ui_target(pos: Vector2) -> String:
	if view_btn != null and view_btn.visible and view_btn.get_global_rect().grow(14.0).has_point(pos):
		return "view"
	if state == State.ATTRACT and overlay.visible:
		if pick_chase.get_global_rect().grow(6.0).has_point(pos):
			return "chase"
		if pick_cockpit.get_global_rect().grow(6.0).has_point(pos):
			return "cockpit"
	return ""

func _ui_hit(pos: Vector2) -> bool:
	return _ui_target(pos) != ""

func _toggle_view() -> void:
	_set_view(not view_cockpit)

func _set_view(cockpit_on: bool) -> void:
	view_btn_bump = 1.0
	if cockpit_on == view_cockpit:
		return
	view_cockpit = cockpit_on
	_apply_view_ui()
	_save_best() # remember the choice for next launch

func _apply_view_ui() -> void:
	if view_mode_label != null:
		view_mode_label.text = "COCKPIT" if view_cockpit else "CHASE"
	if pick_chase != null:
		pick_chase.add_theme_stylebox_override("panel", _style_off if view_cockpit else _style_on)
		pick_cockpit.add_theme_stylebox_override("panel", _style_on if view_cockpit else _style_off)

func _auto_quality(real_delta: float) -> void:
	if not AUTO_QUALITY or _q_hold:
		return
	_q_t += real_delta
	_q_frames += 1
	if _q_t < 3.0:
		return
	var fps := _q_frames / _q_t
	_q_t = 0.0
	_q_frames = 0
	if _look_t < 2.5:
		return # ignore the first seconds (shader warm-up)
	if quality > 0 and fps >= 58.0 and not _q_raised:
		# device was marked slow on an earlier launch but runs smoothly now: try one level up (once per session)
		_q_raised = true
		_set_quality(quality - 1)
		_save_best()
		print("Hold Course: auto quality -> %d (%.0f fps)" % [quality, fps])
	elif fps < AUTO_Q_MIN_FPS and quality < 2:
		_set_quality(quality + 1)
		_save_best() # remember it, so a slow device starts light next launch
		print("Hold Course: auto quality -> %d (%.0f fps)" % [quality, fps])

func _set_quality(q: int) -> void:
	quality = clampi(q, 0, 2)
	env_look.glow_enabled = LOOK_GLOW and quality < 1
	sky_root.get_node("Nebula").visible = quality < 2
	sky_root.get_node("Atmo").visible = quality < 2

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if best_m > 0.0 or best_score > 0:
			_save_best()

func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_m = float(cfg.get_value("run", "best_m", 0.0))
		best_score = int(cfg.get_value("run", "best_score", 0))
		view_cockpit = str(cfg.get_value("settings", "view", "chase")) == "cockpit"
		_saved_quality = int(cfg.get_value("settings", "quality", 0))
		view_blend = 1.0 if view_cockpit else 0.0

func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("run", "best_m", best_m)
	cfg.set_value("run", "best_score", best_score)
	cfg.set_value("settings", "view", "cockpit" if view_cockpit else "chase")
	cfg.set_value("settings", "quality", quality)
	cfg.save(SAVE_PATH) # on web, user:// is IndexedDB and syncs on close

func _web_setup() -> void:
	if not OS.has_feature("web"):
		return
	# Ask for fullscreen on the first tap on touch devices (browsers only allow it inside a gesture).
	# iPhone Safari has no element fullscreen; the guard just skips it there.
	JavaScriptBridge.eval("""
	(function(){
	  var c = document.getElementById('canvas') || document.querySelector('canvas');
	  if (!c) return;
	  var go = function(){
	    try {
	      if (!window.matchMedia || !window.matchMedia('(pointer: coarse)').matches) return;
	      var el = document.documentElement;
	      var rf = el.requestFullscreen || el.webkitRequestFullscreen;
	      if (rf && !document.fullscreenElement) { var p = rf.call(el); if (p && p.catch) p.catch(function(){}); }
	    } catch(e) {}
	  };
	  c.addEventListener('touchend', go, {once:true});
		})();
	""", true)

# ---------------------------------------------------------------- free-roam world

func _build_dust() -> void:
	# short soft streaks of space dust that stay put in the world: they slide past as you fly,
	# so turning and speed read clearly in an open sky
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.05
	for ax: Vector3 in [Vector3(1, 0, 0), Vector3(0, 1, 0)]:
		var h0 := -ax * w * 0.5 + Vector3(0, 0, 0.5)
		var h1 := ax * w * 0.5 + Vector3(0, 0, 0.5)
		var t := Vector3(0, 0, -0.5)
		for v in [[h0, Vector2(0, 1)], [h1, Vector2(1, 1)], [t, Vector2(0.5, 0)]]:
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var mesh := st.commit()
	dust_mat = HoldVisuals.smat(SH_DUST, {"energy": 1.6})
	mesh.surface_set_material(0, dust_mat)
	dust = MultiMesh.new()
	dust.transform_format = MultiMesh.TRANSFORM_3D
	dust.use_colors = true
	dust.mesh = mesh
	dust.instance_count = DUST_COUNT
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = dust
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 1000.0
	add_child(mmi)
	var h := DUST_BOX * 0.5
	for i in DUST_COUNT:
		dust_pos.append(START_POS + Vector3(rng.randf_range(-h, h), rng.randf_range(-h, h), rng.randf_range(-h, h)))
		var c := Color(0.55, 0.8, 1.0).lerp(Color(1, 1, 1), rng.randf()) * rng.randf_range(0.35, 1.0)
		c.a = 1.0
		dust.set_instance_color(i, c)

func _update_dust(_delta: float) -> void:
	var h := DUST_BOX * 0.5
	var len := clampf(ship.speed * 0.07, 1.0, 4.0)
	var b := ship.flight_basis * Basis.from_scale(Vector3(1, 1, len))
	var c := ship.position
	for i in DUST_COUNT:
		var r := dust_pos[i] - c
		if absf(r.x) > h or absf(r.y) > h or absf(r.z) > h:
			r = Vector3(wrapf(r.x, -h, h), wrapf(r.y, -h, h), wrapf(r.z, -h, h))
			dust_pos[i] = c + r
		dust.set_instance_transform(i, Transform3D(b, dust_pos[i]))

func _soft_sprite(col: Color, inten: float, s: float, pos: Vector3, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	mi.material_override = HoldVisuals.smat(HoldVisuals.SH_SOFT, {"color": col, "intensity": inten,
		"core_k": 3.0, "halo_k": 1.2, "halo_a": 0.5, "streak": 0.0})
	mi.position = pos
	mi.scale = Vector3(s, s, 1)
	mi.extra_cull_margin = 400.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else self).add_child(mi)
	return mi

func _build_landmarks() -> void:
	neb_tex = HoldVisuals.nebula_texture(rng.randi(), 128)
	# --- NEBULA: a cluster of big soft glowing cloud puffs (magenta / violet / a little teal)
	var nz: Dictionary = ZONES[0]
	var nc: Vector3 = nz["c"]
	var cols := [Color(1.0, 0.2, 0.85), Color(0.55, 0.15, 1.0), Color(0.9, 0.1, 0.55), Color(0.2, 0.7, 1.0)]
	for i in 10:
		var mi := MeshInstance3D.new()
		mi.mesh = QuadMesh.new()
		var col: Color = cols[i % cols.size()]
		mi.material_override = HoldVisuals.smat(SH_CLOUD, {"tex": neb_tex, "color": col,
			"intensity": rng.randf_range(0.45, 0.75), "rot": rng.randf() * TAU})
		var off := Vector3(rng.randfn(), rng.randfn() * 0.45, rng.randfn()) * 70.0
		mi.position = nc + off
		var s := rng.randf_range(120.0, 210.0)
		mi.scale = Vector3(s, s, 1)
		mi.extra_cull_margin = 500.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.name = "NebulaPuff%d" % i
		add_child(mi)
	var g_NebulaCore := _soft_sprite(Color(1.0, 0.25, 0.8), 0.35, 260.0, nc)
	g_NebulaCore.name = "NebulaCore"
	big_glows.append([g_NebulaCore, 0.35])
	# --- RING FIELD: ~40 drifting, slowly tumbling neon hoops (decor, one MultiMesh draw)
	var rz: Dictionary = ZONES[1]
	var rc: Vector3 = rz["c"]
	var tor := TorusMesh.new()
	tor.inner_radius = 0.93
	tor.outer_radius = 1.0
	tor.rings = 40
	tor.ring_segments = 6
	tor.surface_set_material(0, HoldVisuals.smat(SH_DECO_RING, {"energy": 1.0}))
	deco = MultiMesh.new()
	deco.transform_format = MultiMesh.TRANSFORM_3D
	deco.use_colors = true
	deco.mesh = tor
	deco.instance_count = 40
	var dcols := [Color(1.0, 0.62, 0.1), Color(1.0, 0.45, 0.05), Color(0.0, 0.75, 1.0), Color(1.0, 0.85, 0.4)]
	for i in deco.instance_count:
		var s := rng.randf_range(2.5, 13.0)
		var p := rc + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.4), rng.randf_range(-1, 1)) * float(rz["r"]) * 0.95
		var bas := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, 0)).scaled(Vector3.ONE * s)
		var axis := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		deco_data.append([Transform3D(bas, p), axis, rng.randf_range(0.05, 0.22), rng.randf() * TAU])
		var dc: Color = dcols[i % dcols.size()] * rng.randf_range(0.35, 0.8)
		dc.a = 1.0
		deco.set_instance_color(i, dc)
		deco.set_instance_transform(i, Transform3D(bas, p))
	var dmi := MultiMeshInstance3D.new()
	dmi.multimesh = deco
	dmi.extra_cull_margin = 500.0
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dmi.name = "RingField"
	add_child(dmi)
	var g_RingFieldGlow := _soft_sprite(Color(1.0, 0.6, 0.1), 0.22, 240.0, rc)
	g_RingFieldGlow.name = "RingFieldGlow"
	big_glows.append([g_RingFieldGlow, 0.22])
	# --- THE QUIET: a dark, calm pocket. From outside: a faint deep-indigo haze; inside the sky
	# dims (see _update_zones). A few very dim slow motes so it is not empty.
	var qz: Dictionary = ZONES[2]
	var qc: Vector3 = qz["c"]
	var g_QuietHaze := _soft_sprite(Color(0.15, 0.2, 0.9), 0.14, 230.0, qc)
	g_QuietHaze.name = "QuietHaze"
	big_glows.append([g_QuietHaze, 0.14])
	for i in 12:
		var p := qc + Vector3(rng.randfn(), rng.randfn() * 0.4, rng.randfn()) * 55.0
		motes.append(_soft_sprite(Color(0.3, 0.4, 1.0), 0.35, rng.randf_range(2.0, 5.0), p))

func _update_landmarks(delta: float) -> void:
	for i in deco_data.size():
		var d: Array = deco_data[i]
		d[3] = d[3] + d[2] * delta
		var t0: Transform3D = d[0]
		var bob := Vector3(0, sin(d[3] * 0.7 + i) * 1.5, 0)
		deco.set_instance_transform(i, Transform3D(Basis(d[1], d[3]) * t0.basis, t0.origin + bob))
	for g: Array in big_glows:
		var mi: MeshInstance3D = g[0]
		var d := cam.global_position.distance_to(mi.global_position) / mi.scale.x
		(mi.material_override as ShaderMaterial).set_shader_parameter("intensity", float(g[1]) * smoothstep(0.35, 1.0, d))
	for i in motes.size():
		motes[i].position.y += sin(_look_t * 0.3 + i) * delta * 0.6

# ---------------------------------------------------------------- portals

func _torus(inner: float, outer: float, rings: int, segs: int) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = rings
	t.ring_segments = segs
	return t

func _build_portals() -> void:
	var r := PORTAL_RADIUS
	var core := _torus(r - 0.25, r + 0.25, 56, 10)
	var glow := QuadMesh.new()
	var gh := r + 3.0
	glow.size = Vector2(gh * 2.0, gh * 2.0)
	var ci := 0
	for g in GROUPS.size():
		var grp: Dictionary = GROUPS[g]
		var pts: Array = grp["pts"]
		var centre := Vector3.ZERO
		for q: Vector3 in pts:
			centre += q / pts.size()
		for i in pts.size():
			var p := Portal.new()
			p.group = g
			p.idx = i
			p.base = pts[i]
			var kind: String = grp["kind"]
			var n: Vector3
			match kind:
				"cluster":
					var out: Vector3 = (p.base - centre)
					n = Vector3(-out.z, 0.0, out.x).normalized().rotated(Vector3.UP, rng.randf_range(-0.4, 0.4))
				"lone":
					n = Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
				_:
					var a: Vector3 = pts[maxi(i - 1, 0)]
					var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
					if i == 0:
						a = START_POS if g == 0 else p.base * 2.0 - b
					n = (b - a).normalized()
			p.normal = n
			if kind == "drift":
				p.drift = DRIFT_AMP
				p.ph = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf_range(0.12, 0.22))
			p.color_i = ci % PORTAL_COLORS.size()
			ci += 1
			p.color = PORTAL_COLORS[p.color_i]
			p.node = Node3D.new()
			var spin := Node3D.new()
			spin.rotation_degrees = Vector3(90, 0, 0)
			p.node.add_child(spin)
			var mi := MeshInstance3D.new()
			mi.mesh = core
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var m := HoldVisuals.smat(HoldVisuals.SH_RING_CORE, {"energy": 1.25})
			mi.material_override = m
			spin.add_child(mi)
			p.mats.append(m)
			p.alphas.append(1.0)
			var gi := MeshInstance3D.new()
			gi.mesh = glow
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var gm := HoldVisuals.smat(HoldVisuals.SH_RING_GLOW, {"ring_r": r, "half_size": gh, "intensity": 1.2})
			gi.material_override = gm
			p.node.add_child(gi)
			p.mats.append(gm)
			p.alphas.append(1.0)
			add_child(p.node)
			# distant soft glow (camera-facing) so rings can be found from anywhere in the sky
			p.beacon = _soft_sprite(p.color, 0.0, 10.0, Vector3.ZERO)
			p.beacon_mat = p.beacon.material_override
			p.beacon_mat.set_shader_parameter("core_k", 9.0)
			p.beacon_mat.set_shader_parameter("halo_k", 2.2)
			p.beacon_mat.set_shader_parameter("halo_a", 0.4)
			portals.append(p)
	_reset_portals()

func _reset_portals() -> void:
	for p in portals:
		p.phase = 1
		p.t = 0.0
		p.fade_in = 1.0
		_place_portal(p)
		p.side = (ship.position - p.node.position).dot(p.normal) if ship != null else 0.0
	target = null
	_last_hit = null
	_since_hit = 99.0

func _place_portal(p: Portal) -> void:
	var pos := p.base
	var n := p.normal
	if p.drift > 0.0:
		var w: float = p.ph.z
		pos += Vector3(sin(_look_t * w + p.ph.x), 0.45 * sin(_look_t * w * 0.7 + p.ph.y), cos(_look_t * w * 0.8 + p.ph.x)) * p.drift
		n = n.rotated(Vector3.UP, 0.25 * sin(_look_t * w * 0.5 + p.ph.y))
	p.node.position = pos
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT
	p.node.basis = Basis.looking_at(n, up)

func _tint_portal(p: Portal, fade: float) -> void:
	for i in p.mats.size():
		p.mats[i].set_shader_parameter("color", p.color)
		p.mats[i].set_shader_parameter("fade", p.alphas[i] * fade)

func _pick_target() -> void:
	# the ring the guidance points to: close + roughly ahead, the next one of a chain preferred
	var fwd := ship.forward()
	var best: Portal = null
	var best_c := INF
	var cur_c := INF
	for p in portals:
		if p.phase != 1 or p.fade_in < 0.5:
			continue
		var d := p.node.position - ship.position
		var dist := d.length()
		var ahead := fwd.dot(d / maxf(dist, 0.01))
		var c := dist * (1.0 + 0.9 * (1.0 - ahead))
		if _last_hit != null and p.group == _last_hit.group and absi(p.idx - _last_hit.idx) == 1:
			c *= 0.55
		if p == target:
			cur_c = c
		if c < best_c:
			best_c = c
			best = p
	if target == null or target.phase != 1 or best_c < cur_c * 0.8:
		target = best

func _update_portals(delta: float) -> void:
	_target_t -= delta
	if _target_t <= 0.0:
		_target_t = 0.25
		_pick_target()
	_since_hit += delta
	if combo > 0 and _since_hit > COMBO_WINDOW:
		combo = 0   # combo just ends quietly: no sound, no message (no fail state)
	for p in portals:
		p.t += delta
		var sc := 1.0
		match p.phase:
			1:
				p.fade_in = minf(p.fade_in + delta / PORTAL_RELIGHT, 1.0)
				if p == target:
					sc = 1.0 + 0.06 * sin(p.t * 6.0)
			2:
				var k := clampf(p.t / 0.5, 0.0, 1.0)
				sc = lerpf(1.0, 1.9, 1.0 - pow(1.0 - k, 3.0))
				if k >= 1.0:
					p.phase = 4
					p.t = 0.0
			4:
				if p.t >= PORTAL_REST:
					p.phase = 1
					p.t = 0.0
					p.fade_in = 0.0
		var old_scale := sc
		_place_portal(p)
		p.node.basis = p.node.basis.orthonormalized() * Basis.from_scale(Vector3.ONE * old_scale)
		var rel := ship.position - p.node.position
		var dist := rel.length()
		var far := clampf((RING_FADE_FAR + 80.0 - dist) / 80.0, 0.0, 1.0)
		var fade := 0.0
		match p.phase:
			1: fade = p.fade_in * far
			2: fade = 1.0 - clampf(p.t / 0.5, 0.0, 1.0)
			4: fade = 0.12 * far
		p.node.visible = fade > 0.003
		if p.node.visible:
			_tint_portal(p, fade)
		# beacon glow: only for glowing rings, grows with distance so it stays visible
		var bk := smoothstep(BEACON_FROM, BEACON_FROM * 2.5, dist) * (p.fade_in if p.phase == 1 else 0.0)
		var tgt := p == target
		var bi := bk * ((0.95 + 0.25 * sin(p.t * 3.0)) if tgt else 0.5)
		p.beacon.visible = bi > 0.005
		if p.beacon.visible:
			p.beacon.position = p.node.position
			var s := clampf(dist * (0.045 if tgt else 0.032), 6.0, 34.0)
			p.beacon.scale = Vector3(s, s, 1)
			p.beacon_mat.set_shader_parameter("intensity", bi)
		# fly-through check: the ship crossed the ring's plane (either direction) inside the ring
		var sd := rel.dot(p.normal)
		if state == State.FLYING and p.phase == 1 and p.fade_in > 0.6 and signf(sd) != signf(p.side) and absf(p.side) < 20.0:
			var radial := (rel - p.normal * sd).length()
			if radial <= PORTAL_HIT_RADIUS * old_scale:
				_portal_hit(p, rel)
		p.side = sd

func _portal_hit(p: Portal, rel: Vector3) -> void:
	if _since_hit <= COMBO_WINDOW:
		combo += 1
	else:
		combo = 1
	_since_hit = 0.0
	portals_hit += 1
	var mult := mini(combo, COMBO_MAX)
	var pts := PORTAL_POINTS * mult
	score += pts
	p.phase = 2
	p.t = 0.0
	_last_hit = p
	if target == p:
		target = null
		_target_t = 0.0
	pop_label.text = "+%d" % pts
	pop_label.add_theme_color_override("font_color", p.color.lerp(Color.WHITE, 0.3))
	pop_t = 0.7
	combo_bump = 1.0
	flash_rect.color = Color(p.color.r, p.color.g, p.color.b, 0.12)
	portal_light.light_color = p.color
	portal_light.light_energy = 1.8
	fov_kick = maxf(fov_kick, 5.0)
	shake = maxf(shake, 0.05)
	# v2 sounds, unchanged: tone on about every 2nd ring, neon pass-through SFX in between
	var right := ship.flight_basis * Vector3.RIGHT
	tones.play_pass(mult, p.color_i, rel.dot(right))

# ---------------------------------------------------------------- zones (colour mood)

func _update_zones(delta: float) -> void:
	var c := cam.global_position
	var tint := Color(0, 0, 0, 0)
	var amb := AMBIENT
	var stars := 1.0
	var bright := 1.0
	var sat := LOOK_SATURATION
	var dcol := Color(0.6, 0.85, 1.0)
	var body := 0.0
	var over := 0.0
	var wind := 0.0
	var best := -1
	var best_w := 0.0
	for i in ZONES.size():
		var z: Dictionary = ZONES[i]
		var zc: Vector3 = z["c"]
		var r: float = z["r"]
		var w := smoothstep(r * 1.25, r * 0.7, c.distance_to(zc))
		zone_w[i] = lerpf(zone_w[i], w, clampf(delta * 1.5, 0.0, 1.0))
		w = zone_w[i]
		if w > best_w:
			best_w = w
			best = i
		var zt: Color = z["tint"]
		tint = tint.lerp(zt, w)
		amb = amb.lerp(z["amb"], w)
		stars = lerpf(stars, z["stars"], w)
		bright = lerpf(bright, z["bright"], w)
		sat = lerpf(sat, z["sat"], w)
		dcol = dcol.lerp(z["dust"], w)
		body += float(z["body_db"]) * w
		over += float(z["over_db"]) * w
		wind += float(z["wind_db"]) * w
	zone_tint.color = tint
	env_look.ambient_light_color = amb
	env_look.adjustment_brightness = bright
	env_look.adjustment_saturation = sat
	stars_mat.set_shader_parameter("energy", 1.5 * stars)
	dust_mat.set_shader_parameter("tint", dcol)
	if ZONE_SOUND_MOOD:
		tones.mood_body_db = body
		tones.mood_over_db = over
		mood_wind_db = wind
		wind_player.volume_db = -24.0 + mood_wind_db
	var now: String = ZONES[best]["name"] if best >= 0 and best_w > 0.55 else ""
	if now != zone_now:
		if now != "" and state == State.FLYING:
			zone_label.text = now
			zone_label_t = 3.2
		zone_now = now

# ---------------------------------------------------------------- loop

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
		if k == KEY_C or k == KEY_V:
			_toggle_view()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventScreenTouch and event.pressed:
		match _ui_target(event.position):
			"view":
				_toggle_view()
				get_viewport().set_input_as_handled()
				return
			"chase":
				_set_view(false)
				get_viewport().set_input_as_handled()
				return
			"cockpit":
				_set_view(true)
				get_viewport().set_input_as_handled()
				return
		if state == State.ATTRACT:
			_start_flight()

func _start_flight() -> void:
	state = State.FLYING
	ship.enabled = true
	overlay.visible = false
	distance_m = 0.0
	score = 0
	combo = 0
	portals_hit = 0
	ship.place(start_pos, start_yaw)
	cam_q = ship.flight_basis.get_rotation_quaternion()
	_reset_portals()
	fov_kick = 10.0
	shake = 0.15
	if not wind_player.playing:
		wind_player.play()
	tones.reset()
	tones.start_drone()

func _process(delta: float) -> void:
	_auto_quality(delta)
	delta = minf(delta, 0.05)
	if state == State.ATTRACT:
		overlay_t += delta
		tap_label.modulate.a = 0.55 + 0.45 * sin(overlay_t * 4.0)
		ship.autopilot_yaw = 0.16
	_update_assist()
	ship.step(delta)
	speed = ship.speed
	if state == State.FLYING:
		distance_m += speed * delta
		if distance_m > best_m or score > best_score:
			best_m = maxf(best_m, distance_m)
			best_score = maxi(best_score, score)
			_best_save_t += delta
			if _best_save_t > 3.0:
				_best_save_t = 0.0
				_save_best()
	_look_t += delta
	_update_portals(delta)
	_update_landmarks(delta)
	_update_dust(delta)
	_update_camera(delta)
	_update_zones(delta)
	_update_look(delta)
	_update_guide()
	_update_hud(delta)
	_web_publish(delta)

func _update_assist() -> void:
	# beginner-friendly: when a glowing ring is close and roughly ahead, the nose eases toward its
	# centre a little (you still steer; a strong slide always wins)
	ship.assist = Vector2.ZERO
	if AIM_ASSIST <= 0.0 or state != State.FLYING or target == null:
		return
	var l := ship.flight_basis.inverse() * (target.node.position - ship.position)
	var dist := l.length()
	if dist > AIM_ASSIST_RANGE or l.z > -4.0:
		return
	var ax := atan2(-l.x, -l.z)
	var ay := atan2(l.y, Vector2(l.x, l.z).length())
	if Vector2(ax, ay).length() > AIM_ASSIST_CONE:
		return
	var k := AIM_ASSIST * (1.0 - ship.steer.length() * 0.7) * smoothstep(AIM_ASSIST_RANGE, AIM_ASSIST_RANGE * 0.5, dist)
	ship.assist = Vector2(ax, ay) * 3.0 * k

func _ease_view(t: float) -> float:
	return 4.0 * t * t * t if t < 0.5 else 1.0 - pow(-2.0 * t + 2.0, 3.0) / 2.0

func _update_camera(delta: float) -> void:
	fov_kick = move_toward(fov_kick, 0.0, delta * 14.0)
	var turn := absf(ship.yaw_rate) / HoldShip.MAX_YAW_RATE
	var chase_fov := fov_base + fov_kick + turn * 2.5
	shake = move_toward(shake, 0.0, delta * 1.5)
	view_blend = move_toward(view_blend, 1.0 if view_cockpit else 0.0, delta / VIEW_TRANSITION)
	var e := _ease_view(view_blend)
	var s := (0.006 + shake) * lerpf(1.0, COCKPIT_SHAKE, e)
	var jitter := Vector3(rng.randf_range(-s, s), rng.randf_range(-s, s), 0)
	# CHASE: behind + above, follows the heading with a soft lag (floaty) and a little of the bank
	var want := (ship.flight_basis * Basis(Vector3.BACK, ship.bank * 0.4)).get_rotation_quaternion()
	cam_q = cam_q.slerp(want, clampf(1.0 - exp(-CAM_FOLLOW * delta), 0.0, 1.0)).normalized()
	var cb := Basis(cam_q)
	var chase_pos := ship.position + cb * CHASE_OFFSET + jitter
	var chase_basis := cb * Basis(Vector3.RIGHT, -0.02)
	if e <= 0.0:
		cam.position = chase_pos
		cam.basis = chase_basis
		cam.fov = chase_fov
	var head_basis := ship.flight_basis * Basis(Vector3.BACK, ship.bank * 0.8)
	var head_pos := ship.position + ship.basis.orthonormalized() * (HEAD_OFFSET * ship.scale.x) + jitter
	cockpit.transform = Transform3D(head_basis, head_pos)
	var cockpit_fov := fov_base + COCKPIT_FOV_ADD + fov_kick * 0.8 + turn * 2.5
	if e > 0.0:
		var q := chase_basis.get_rotation_quaternion().slerp(head_basis.get_rotation_quaternion(), e)
		cam.basis = Basis(q)
		cam.position = chase_pos.lerp(head_pos, e)
		cam.fov = lerpf(chase_fov, cockpit_fov, e)
	var inside := e >= VIEW_SWAP_AT
	if inside != view_inside:
		view_inside = inside
		for part in ship_parts:
			part.visible = not inside
		cockpit.visible = inside
		flash_rect.color = Color(0.0, 0.03, 0.08, 0.35)
	if cockpit.visible:
		# radar = top-down map around the ship: blip shows where the guided ring is (200 m = rim)
		var rel := Vector3.ZERO
		if target != null:
			var l := ship.flight_basis.inverse() * (target.node.position - ship.position)
			rel = Vector3(l.x * 16.0 / 200.0, -l.z * 16.0 / 200.0, -l.length())
		cockpit.tick(delta, mini(combo, COMBO_MAX) if state == State.FLYING else 0, target != null, rel)

func _update_look(delta: float) -> void:
	sky_root.position = cam.global_position
	var col := Color(0.4, 0.5, 0.8)
	var energy := 0.25
	if target != null:
		var d := target.node.position.distance_to(ship.position)
		var near := clampf(1.0 - d / 160.0, 0.0, 1.0)
		col = target.color
		energy = lerpf(0.2, 0.85, near * near)
	portal_light.light_color = portal_light.light_color.lerp(col, clampf(delta * 4.0, 0.0, 1.0))
	portal_light.light_energy = maxf(lerpf(portal_light.light_energy, energy, clampf(delta * 3.0, 0.0, 1.0)), 0.0)
	var flick := 1.0 + 0.06 * sin(_look_t * 31.0) + 0.04 * sin(_look_t * 17.3)
	var thrust := 1.0 + ship.steer.length() * 0.25
	for i in flare_mats.size():
		flare_mats[i].set_shader_parameter("intensity", 1.4 * flick * thrust)
	plume_mat.set_shader_parameter("intensity", 1.3 * flick * thrust)

func _update_guide() -> void:
	# soft edge arrow toward the guided ring, only while it is off screen (or behind you)
	guide_on = false
	if state == State.FLYING and target != null:
		var l := cam.global_transform.basis.inverse() * (target.node.position - cam.global_position)
		var vs := get_viewport().get_visible_rect().size
		var on := false
		if l.z < 0.0:
			var sp := cam.unproject_position(target.node.position)
			on = Rect2(Vector2.ZERO, vs).grow(-vs.x * 0.06).has_point(sp)
		if not on:
			guide_on = true
			var d := Vector2(l.x, -l.y)
			if d.length() < 0.001:
				d = Vector2(0, 1)
			guide_dir = d.normalized()
			guide_col = target.color
	guide.queue_redraw()

func _draw_guide() -> void:
	if not guide_on:
		return
	var vs := guide.get_viewport_rect().size
	var c := vs * 0.5
	var hw := vs * 0.5 - Vector2(64, 120)
	var k := minf(hw.x / maxf(absf(guide_dir.x), 0.001), hw.y / maxf(absf(guide_dir.y), 0.001))
	var p := c + guide_dir * k
	var a := 0.5 + 0.25 * sin(_look_t * 4.0)
	var fwd := guide_dir
	var side := Vector2(-fwd.y, fwd.x)
	var col := guide_col
	col.a = a * 0.35
	guide.draw_circle(p, 34.0, col)
	col.a = a
	var tip := p + fwd * 22.0
	var pts := PackedVector2Array([tip, p - fwd * 10.0 + side * 18.0, p - fwd * 2.0, p - fwd * 10.0 - side * 18.0])
	guide.draw_colored_polygon(pts, col)

func _build_hud_free() -> void:
	var root: Control = score_label.get_parent()
	# zone colour mood: a full-screen tint under the HUD (above the 3D view)
	zone_tint = ColorRect.new()
	zone_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	zone_tint.color = Color(0, 0, 0, 0)
	zone_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(zone_tint)
	root.move_child(zone_tint, 0)
	guide = Control.new()
	guide.set_anchors_preset(Control.PRESET_FULL_RECT)
	guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.draw.connect(_draw_guide)
	root.add_child(guide)
	root.move_child(guide, 2)
	zone_label = _label(root, 46, HORIZONTAL_ALIGNMENT_CENTER)
	zone_label.add_theme_font_override("font", _font_bold)
	zone_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	zone_label.offset_left = -340
	zone_label.offset_right = 340
	zone_label.offset_top = 250
	zone_label.offset_bottom = 310
	zone_label.modulate = Color(1, 1, 1, 0)
	var sub := _label(overlay, 38, HORIZONTAL_ALIGNMENT_CENTER)
	sub.text = "FREE ROAM"
	sub.add_theme_color_override("font_color", Color(1.0, 0.45, 0.85))
	sub.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	sub.offset_left = -360
	sub.offset_right = 360
	sub.offset_top = -62
	sub.offset_bottom = -12

func _update_hud(delta: float) -> void:
	if state == State.FLYING:
		score_label.text = str(score)
		combo_label.text = "x%d COMBO" % mini(combo, COMBO_MAX) if combo >= 2 else ""
		best_label.text = "BEST %d" % maxi(best_score, score)
		var lit := 0
		for p in portals:
			if p.phase == 1:
				lit += 1
		dist_label.text = "%d RINGS GLOWING" % lit
		speed_label.text = "EDGE OF THE SKY - TURNING BACK" if ship.turning_back else (zone_now if zone_now != "" else "OPEN SKY")
	else:
		score_label.text = ""
		combo_label.text = ""
		best_label.text = ("BEST %d" % best_score) if best_score > 0 else ""
		dist_label.text = ""
		speed_label.text = ""
	zone_label_t = maxf(zone_label_t - delta, 0.0)
	zone_label.modulate.a = clampf(minf(zone_label_t / 0.8, (3.2 - zone_label_t) / 0.6), 0.0, 1.0) * 0.85
	view_btn_bump = move_toward(view_btn_bump, 0.0, delta * 5.0)
	view_btn.scale = Vector2.ONE * (1.0 - 0.1 * view_btn_bump)
	combo_bump = move_toward(combo_bump, 0.0, delta * 4.0)
	combo_label.scale = Vector2.ONE * (1.0 + 0.25 * combo_bump)
	pop_t = maxf(pop_t - delta, 0.0)
	pop_label.modulate.a = clampf(pop_t / 0.3, 0.0, 1.0)
	pop_label.offset_top = -260 - (0.7 - pop_t) * 60.0
	pop_label.offset_bottom = pop_label.offset_top + 80
	flash_rect.color.a = move_toward(flash_rect.color.a, 0.0, delta * 2.5)

# ---------------------------------------------------------------- web glue

func _frac(c: Control) -> Array:
	if c == null or not c.is_visible_in_tree():
		return []
	var vs := get_viewport().get_visible_rect().size
	var r := c.get_global_rect()
	return [snappedf(r.get_center().x / vs.x, 0.0001), snappedf(r.get_center().y / vs.y, 0.0001)]

func _web_publish(delta: float) -> void:
	if not OS.has_feature("web"):
		return
	_js_t += delta
	if _js_t < 0.1:
		return
	_js_t = 0.0
	var tl := Vector3.ZERO
	var td := 0.0
	var ti := -1
	if target != null:
		tl = ship.flight_basis.inverse() * (target.node.position - ship.position)
		td = tl.length()
		ti = portals.find(target)
	var lit := 0
	for p in portals:
		if p.phase == 1:
			lit += 1
	var d := {
		"state": "flying" if state == State.FLYING else "attract", "mode": "freeroam",
		"x": ship.position.x, "y": ship.position.y, "z": ship.position.z,
		"yaw": ship.yaw, "pitch": ship.pitch, "yawRate": ship.yaw_rate, "pitchRate": ship.pitch_rate,
		"speed": ship.speed, "holding": ship.holding, "assistYaw": ship.assist_used, "steerX": ship.steer.x, "steerY": ship.steer.y,
		"distance": int(distance_m), "distFromCentre": Vector2(ship.position.x, ship.position.z).length(),
		"turningBack": ship.turning_back, "areaRadius": ship.area_radius,
		"obstacles": false, "crashes": 0, "rocks": 0,
		"score": score, "bestScore": best_score, "combo": combo, "portalsHit": portals_hit,
		"portalsTotal": portals.size(), "portalsLit": lit,
		"target": target != null, "targetIndex": ti, "tgtX": tl.x, "tgtY": tl.y, "tgtZ": tl.z, "tgtDist": td,
		"guideShown": guide_on, "zone": zone_now, "zoneW": zone_w, "zoneSound": ZONE_SOUND_MOOD,
		"fps": Engine.get_frames_per_second(),
		"soundSeq": tones.step, "lastNote": tones.last_note, "noteHist": tones.note_hist, "voiceHist": tones.voice_hist,
		"toneSynthMs": tones.synth_ms, "toneBuffers": tones.buffers.size(), "toneJobs": tones._jobs.size(),
		"lastKind": tones.last_kind, "kindHist": tones.kind_hist,
		"quality": quality, "view": "cockpit" if view_cockpit else "chase", "viewBlend": view_blend,
		"viewTransition": view_blend != (1.0 if view_cockpit else 0.0), "viewInside": view_inside,
		"viewBtn": _frac(view_btn), "pickChase": _frac(pick_chase), "pickCockpit": _frac(pick_cockpit),
	}
	JavaScriptBridge.eval("window.holdCourse=" + JSON.stringify(d) + ";", true)
