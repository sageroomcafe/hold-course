extends SceneTree
## headless flight sim with test-harness-like lag: godot --headless --fixed-fps 20 --path game-freeroam -s ../build-freeroam/tools/sim2.gd
var main
var t := 0.0
var hist: Array = []
var G := 2.2
var D := 0.9
var LAG := 3
func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv[0] == "G": G = float(kv[1])
		if kv[0] == "D": D = float(kv[1])
		if kv[0] == "LAG": LAG = int(kv[1])
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
func _process(delta: float) -> bool:
	t += delta
	if t > 0.5 and main.state == 0:
		main._start_flight()
	if main.state == 1:
		var s := Vector2.ZERO
		if main.target != null:
			var l: Vector3 = main.ship.flight_basis.inverse() * (main.target.node.position - main.ship.position)
			var ax := atan2(l.x, -l.z)
			var ay := atan2(l.y, Vector2(l.x, l.z).length())
			if absf(ax) > 1.1 and l.length() < 70.0:
				ax = 0.0
			s = Vector2(ax * G + main.ship.yaw_rate * D, ay * G - main.ship.pitch_rate * D - main.ship.pitch * 0.3).limit_length(0.95)
			var ln := s.length()
			if ln > 0.0:
				s = s / ln * (ln * 0.45 + ln * ln * 0.55)
		hist.append(s)
		main.ship.sim_stick = hist[maxi(hist.size() - 1 - LAG, 0)]
		main.ship.holding = true   # finger is down (no auto-level / aim help)
	if t > 60.0:
		print("G=%.1f D=%.1f LAG=%d hits=%d in 60 s" % [G, D, LAG, main.portals_hit])
		return true
	return false
