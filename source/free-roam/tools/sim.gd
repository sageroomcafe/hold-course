extends SceneTree
## headless flight sim: godot --headless --path game-freeroam -s ../build-freeroam/tools/sim.gd
var main
var t := 0.0
var last_print := 0.0
var mode := 0
func _initialize() -> void:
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
			var dist: float = l.length()
			if absf(ax) > 1.1 and dist < 70.0:
				ax = 0.0   # ring beside us and close: fly on a bit, then loop back (turn radius ~31 m)
			s = Vector2(ax * 2.2 + main.ship.yaw_rate * 0.9, ay * 2.2 - main.ship.pitch_rate * 0.9 - main.ship.pitch * 0.3).limit_length(0.95)
			if mode == 1:
				s = Vector2.ZERO
			# emulate the touch response curve
			var ln := s.length()
			if ln > 0.0:
				s = s / ln * (ln * 0.45 + ln * ln * 0.55)
		main.ship.sim_stick = s
		if t - last_print > 2.0:
			last_print = t
			var tg = main.target
			print("t=%.1f pos=%s hits=%d score=%d tgt=%s dist=%.1f" % [t, str(main.ship.position.snapped(Vector3.ONE)), main.portals_hit, main.score,
				str(main.portals.find(tg)), (tg.node.position.distance_to(main.ship.position) if tg else -1.0)])
	return t > 60.0
