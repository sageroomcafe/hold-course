extends RefCounted
class_name HoldVisuals
## 2026-11-01 v2 (Daniel): "sleek, hyper-realistic; dark parts dark, colours vibrantly saturated".
## Shared look pieces, all generated in code ONCE at startup (no texture files):
##  - tiny unshaded shaders for neon rings, ring glow, stars, speed streaks, soft billboards
##    (engine flares, sun), nebula backdrop and the distant planet
##  - the sleek ship hull built from a handful of merged meshes (few draw calls)
## Everything here runs on the Compatibility renderer (WebGL 2). Glow halos are drawn analytically
## in the shaders (additive), so the neon looks lit even where real bloom is weak or turned off.

## Overall brightness of the neon (values > 1 feed the renderer's glow pass).
const NEON_HDR := 1.0

# ------------------------------------------------------------------ shaders
const SH_RING_CORE := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float fade = 1.0;
uniform float energy = 1.0;
void fragment() {
	// facing the eye = white-hot centre of the tube, edges = deep saturated colour
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float core = pow(f, 5.0);
	vec3 c = color.rgb * (0.55 + 1.1 * f) + vec3(1.0) * core * 1.1;
	ALBEDO = c * energy;
	ALPHA = clamp(fade, 0.0, 1.0);
}
"""

const SH_RING_GLOW := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float fade = 1.0;
uniform float ring_r = 3.5;     // metres
uniform float half_size = 6.0;  // metres (quad half width)
uniform float intensity = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float d = (r - ring_r / half_size) * half_size;  // metres from the tube centre line
	// slight chromatic split: red fringe outside, blue fringe inside
	vec3 dd = vec3(d - 0.05, d, d + 0.05);
	vec3 tight = exp(-dd * dd * 20.0);
	vec3 wide = exp(-abs(dd) * 1.5);
	vec3 g = color.rgb * (tight * 0.75 + wide * 0.32);
	float fill = smoothstep(ring_r, 0.0, r) * 0.035;
	float edge = smoothstep(1.0, 0.8, r);
	ALBEDO = (g + color.rgb * fill) * edge * intensity;
	ALPHA = clamp(fade, 0.0, 1.0);
}
"""

const SH_STARS := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float energy = 1.0;
varying float phase;
void vertex() {
	phase = float(INSTANCE_ID) * 1.618;
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r2 = dot(p, p);
	float core = exp(-r2 * 30.0);
	float halo = exp(-r2 * 6.0) * 0.18;
	float tw = 1.0 + 0.16 * sin(TIME * (1.1 + fract(phase) * 2.6) + phase * 7.0);
	ALBEDO = COLOR.rgb * (core + halo) * tw * energy;
	ALPHA = 1.0;
}
"""

const SH_STREAK := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform float energy = 1.0;
void fragment() {
	// UV.y: 0 = tail (far), 1 = head (nearest the ship); UV.x across
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float head = pow(UV.y, 2.2) * smoothstep(1.0, 0.94, UV.y);
	ALBEDO = COLOR.rgb * head * across * energy;
	ALPHA = COLOR.a;
}
"""

const SH_SOFT := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0);
uniform float intensity = 1.0;
uniform float core_k = 18.0;
uniform float halo_k = 3.0;
uniform float halo_a = 0.35;
uniform float streak = 0.0;
void vertex() {
	// camera-facing billboard that keeps the node's scale
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * sx, INV_VIEW_MATRIX[1] * sy, INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r2 = dot(p, p);
	float g = exp(-r2 * core_k) + exp(-r2 * halo_k) * halo_a;
	g += streak * exp(-abs(p.y) * 60.0) * (1.0 - abs(p.x)) * (1.0 - abs(p.x));
	g *= smoothstep(1.0, 0.85, max(abs(p.x), abs(p.y)));
	ALBEDO = color.rgb * g * intensity;
	ALPHA = 1.0;
}
"""

const SH_PLANET := """
shader_type spatial;
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 sun_dir = vec3(0.5, 0.5, -0.5);
uniform vec4 base_a : source_color = vec4(0.05, 0.12, 0.3, 1.0);
uniform vec4 base_b : source_color = vec4(0.25, 0.55, 0.7, 1.0);
uniform vec4 atmo : source_color = vec4(0.2, 0.6, 1.0, 1.0);
varying vec3 wn;
varying vec3 lp;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lp = VERTEX;
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float ndl = dot(n, normalize(sun_dir));
	float lit = smoothstep(-0.05, 0.55, ndl);
	// latitude bands, gently warped (planar projection: no pole pinching)
	float w = texture(noise, lp.xz * 0.35 + 0.2).r;
	float bands = texture(noise, vec2(lp.x * 0.12 + w * 0.25, lp.y * 1.6 + w * 0.3)).r;
	vec3 surf = mix(base_a.rgb, base_b.rgb, smoothstep(0.25, 0.85, bands));
	float fres = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	vec3 c = surf * lit;
	c += atmo.rgb * fres * smoothstep(-0.2, 0.45, ndl) * 1.6;
	ALBEDO = c;
}
"""

const SH_ATMO := """
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 sun_dir = vec3(0.5, 0.5, -0.5);
uniform vec4 atmo : source_color = vec4(0.2, 0.6, 1.0, 1.0);
uniform float limb = 0.3;
varying vec3 wn;
void vertex() {
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wn);
	vec3 v = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float k = clamp(-dot(n, v) / limb, 0.0, 1.0);
	float l = smoothstep(-0.35, 0.6, dot(-n, normalize(sun_dir)) * -1.0);
	ALBEDO = atmo.rgb * pow(k, 2.2) * l * 1.2;
	ALPHA = 1.0;
}
"""

const SH_FLAT := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.0, 1.0, 1.0, 1.0);
uniform float energy = 1.0;
void fragment() {
	ALBEDO = color.rgb * energy;
}
"""

const SH_PLUME := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(0.3, 0.8, 1.0, 1.0);
uniform float intensity = 1.0;
void fragment() {
	// UV.y 0 at the nozzle -> 1 at the tail; UV.x around
	float along = pow(1.0 - UV.y, 2.0);
	float f = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	vec3 c = mix(color.rgb, vec3(1.0), along * f * 0.6);
	ALBEDO = c * along * f * intensity;
	ALPHA = 1.0;
}
"""

static var _cache := {}

static func shader(code: String) -> Shader:
	if _cache.has(code):
		return _cache[code]
	var s := Shader.new()
	s.code = code
	_cache[code] = s
	return s

static func smat(code: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader(code)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m

# ------------------------------------------------------------------ nebula (baked once)
## Bakes the nebula into a small RGB texture at startup (one texture read per pixel at runtime,
## instead of evaluating noise every frame). Deep purple -> teal, mostly dark, fine wisps.
static func nebula_texture(seed_i: int, size := 192) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	n.frequency = 0.008 * 192.0 / size
	var big := n.get_image(size, size, false, false, true).get_data()
	n.seed = seed_i + 7
	n.fractal_octaves = 5
	n.frequency = 0.03 * 192.0 / size
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var det := n.get_image(size, size, false, false, true).get_data()
	var bpp := big.size() / (size * size)
	var dpp := det.size() / (size * size)
	var out := PackedByteArray()
	out.resize(size * size * 3)
	var deep := Vector3(0.42, 0.04, 0.85)
	var teal := Vector3(0.0, 0.62, 0.78)
	var hot := Vector3(1.0, 0.12, 0.6)
	var half := size * 0.5
	for y in size:
		for x in size:
			var i := y * size + x
			var b := big[i * bpp] / 255.0
			var d := det[i * dpp] / 255.0
			var dx := (x - half) / half
			var dy := (y - half) / half
			# one long soft diagonal band (like a galactic arm), not separate puffs
			var along := (dx + dy) * 0.7071
			var across := (dx - dy) * 0.7071 + 0.18 * sin(along * 3.0)
			var edge := clampf(1.0 - along * along, 0.0, 1.0) * exp(-across * across * 9.0)
			var body := clampf((b - 0.3) / 0.5, 0.0, 1.0)
			var dens := (0.15 + 0.85 * body * body) * (0.35 + 0.8 * d * d) * edge * 1.3
			var col := deep.lerp(teal, clampf((b - 0.55) / 0.3, 0.0, 1.0))
			col = col.lerp(hot, clampf((d * body - 0.55) / 0.35, 0.0, 1.0) * 0.6)
			col *= dens
			out[i * 3] = clampi(int(col.x * 255.0), 0, 255)
			out[i * 3 + 1] = clampi(int(col.y * 255.0), 0, 255)
			out[i * 3 + 2] = clampi(int(col.z * 255.0), 0, 255)
	var img := Image.create_from_data(size, size, false, Image.FORMAT_RGB8, out)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------ noise texture
static func noise_texture(seed_i: int, size := 256) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed_i
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012 * 256.0 / size
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 5
	n.fractal_gain = 0.55
	var img := n.get_seamless_image(size, size, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------ mesh helpers
## Godot treats CLOCKWISE triangles (seen from outside) as front faces.
## orient() fixes every triangle to that winding, pointing away from `centre`
## (or from the z axis line through `centre` when axis is true), so parts can be listed in any order.
static func orient(tris: PackedVector3Array, centre: Vector3, axis := false) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var m := (a + b + c) / 3.0
		var ref := Vector3(centre.x, centre.y, m.z) if axis else centre
		var n := (b - a).cross(c - a)
		if n.dot(m - ref) > 0.0:   # counter-clockwise from outside -> flip
			out.append_array([a, c, b])
		else:
			out.append_array([a, b, c])
	return out

## Flat-shaded triangle list (already clockwise-from-outside) -> SurfaceTool (crisp faceted look).
static func add_facets(st: SurfaceTool, tris: PackedVector3Array) -> void:
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var c := tris[i + 2]
		var nrm := -(b - a).cross(c - a).normalized()
		for v in [a, b, c]:
			st.set_normal(nrm)
			st.add_vertex(v)

static func quad(arr: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	arr.append_array([a, b, c, a, c, d])

## Thin glowing line as a tiny box between two points (used with unshaded, double-sided materials).
static func line_box(arr: PackedVector3Array, a: Vector3, b: Vector3, w: float) -> void:
	var f := (b - a).normalized()
	var up := Vector3.UP if absf(f.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var r := f.cross(up).normalized() * w * 0.5
	var u := r.cross(f).normalized() * w * 0.5
	var c := [a - r - u, a + r - u, a + r + u, a - r + u, b - r - u, b + r - u, b + r + u, b - r + u]
	for q in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
		quad(arr, c[q[0]], c[q[1]], c[q[2]], c[q[3]])

## Swept delta wing with a raised spine (thick root, knife-thin tip). Returns oriented triangles.
static func wing(side: float) -> PackedVector3Array:
	var s := side
	var rl := Vector3(0.2 * s, -0.02, -0.25)   # root leading
	var rt := Vector3(0.26 * s, -0.02, 0.72)   # root trailing
	var tt := Vector3(1.18 * s, -0.08, 0.82)   # tip trailing
	var tl := Vector3(1.08 * s, -0.08, 0.5)    # tip leading
	var spine_r := Vector3(0.24 * s, 0.04, 0.3)
	var spine_t := Vector3(1.12 * s, -0.065, 0.68)
	var under_r := Vector3(0.24 * s, -0.065, 0.3)
	var under_t := Vector3(1.12 * s, -0.095, 0.68)
	var arr := PackedVector3Array()
	for f in [[rl, spine_r, spine_t, tl], [spine_r, rt, tt, spine_t], [rl, tl, under_t, under_r],
			[under_r, under_t, tt, rt], [tl, spine_t, tt, under_t]]:
		quad(arr, f[0], f[1], f[2], f[3])
	var cen := (rl + rt + tt + tl) / 4.0 + Vector3(0, -0.01, 0)
	return orient(arr, cen)

## Faceted fuselage: 7-sided cross sections at stations along z (nose at -Z).
static func fuselage() -> PackedVector3Array:
	var st := [[-1.2, 0.0, 0.0, 0.0], [-0.75, 0.12, 0.08, -0.05], [-0.25, 0.22, 0.14, -0.09],
		[0.25, 0.28, 0.15, -0.1], [0.62, 0.3, 0.12, -0.1], [0.86, 0.25, 0.08, -0.07]]
	var rings: Array = []
	for s in st:
		var z: float = s[0]
		var w: float = s[1]
		var t: float = s[2]
		var b: float = s[3]
		rings.append([Vector3(0, t, z), Vector3(w * 0.62, t * 0.82, z), Vector3(w, t * 0.1, z),
			Vector3(w * 0.7, b, z), Vector3(-w * 0.7, b, z), Vector3(-w, t * 0.1, z), Vector3(-w * 0.62, t * 0.82, z)])
	var arr := PackedVector3Array()
	for i in rings.size() - 1:
		var a: Array = rings[i]
		var c: Array = rings[i + 1]
		var n := a.size()
		for k in n:
			var k2 := (k + 1) % n
			if i == 0:
				arr.append_array([a[k], c[k2], c[k]])
			else:
				quad(arr, a[k], a[k2], c[k2], c[k])
	var out := orient(arr, Vector3(0, 0.02, 0), true)
	# rear cap faces backwards (+Z)
	var last: Array = rings[rings.size() - 1]
	var cap := PackedVector3Array()
	var ctr := Vector3(0, 0.0, last[0].z)
	for k in last.size():
		cap.append_array([ctr, last[k], last[(k + 1) % last.size()]])
	out.append_array(orient(cap, ctr - Vector3(0, 0, 1)))
	return out

## Twin canted tail fins (thin plates).
static func fins() -> PackedVector3Array:
	var out := PackedVector3Array()
	for s in [-1.0, 1.0]:
		var b0 := Vector3(0.14 * s, 0.12, 0.35)
		var b1 := Vector3(0.18 * s, 0.1, 0.84)
		var t0 := Vector3(0.26 * s, 0.28, 0.76)
		var t1 := Vector3(0.28 * s, 0.28, 0.9)
		var off := Vector3(0.016 * s, -0.004, 0)
		var arr := PackedVector3Array()
		quad(arr, b0, b1, t1, t0)
		quad(arr, b0 + off, t0 + off, t1 + off, b1 + off)
		quad(arr, b0, t0, t0 + off, b0 + off)
		quad(arr, t0, t1, t1 + off, t0 + off)
		out.append_array(orient(arr, (b0 + b1 + t0 + t1) / 4.0 + off * 0.5))
	return out
