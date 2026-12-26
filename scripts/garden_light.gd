class_name GardenLight
extends ColorRect


## Local time and the selected background drive this layer. No simulation
## random numbers are consumed by the motes, window beams or tropical rain.
var habitat: StringName = &"forest"
var night := false
var _time := 0.0


func set_night(value: bool) -> void:
	night = value
	color = Color(0.045, 0.096, 0.26, 0.55 if night else 0.0)


func _process(delta: float) -> void:
	_time = fmod(_time + delta, TAU * 100.0)
	queue_redraw()


func _draw() -> void:
	if size.x <= 0 or size.y <= 0:
		return
	var scale_factor := minf(size.x / 720.0, size.y / 1280.0)
	if habitat == &"indoor":
		_window_light()
	elif habitat == &"rainforest":
		_rain()
	elif night:
		_moon(size * Vector2(0.71, 0.37), 38 * scale_factor)
	for i in 22:
		var t := _time * (0.15 + 0.02 * (i % 7)) + i
		var p := size * Vector2(fposmod(i * 0.618, 1.0), 0.16 + fposmod(i * 0.293, 0.68))
		p += Vector2(24 * sin(t), 38 * cos(t + i)) * scale_factor
		var pulse := 0.5 + 0.5 * sin(3.0 * t)
		var hue := Color("f6ffaf") if night and habitat == &"forest" else Color("fff4cc")
		hue.a = pulse * (0.95 if night else 0.57)
		if night:
			draw_circle(p, (6.0 + pulse * 5) * scale_factor, Color(hue, hue.a * 0.12))
		draw_circle(p, (1.4 + 1.8 * pulse) * scale_factor, hue)


func _moon(center: Vector2, radius: float) -> void:
	for i in range(12, 0, -1):
		draw_circle(center, radius * (1.0 + 0.12 * i), Color(0.94, 0.94, 1, 0.023))
	# Two intersecting disks form a crescent with a transparent inner edge.
	var points := PackedVector2Array()
	var shift := Vector2(0.56, -0.36)
	var a := shift.angle()
	var cut := acos(shift.length() * 0.5)
	for i in 41:
		points.append(center + radius * Vector2.from_angle(lerpf(a + cut, a + TAU - cut, i / 40.0)))
	for i in range(1, 32):
		points.append(center + radius * (shift + Vector2.from_angle(lerpf(a + PI + cut, a + PI - cut, i / 32.0))))
	draw_colored_polygon(points, Color("ffedba"))
	points.append(points[0])
	draw_polyline(points, Color("fff9dc"), 1.6, true)


func _window_light() -> void:
	var light := Color(0.72, 0.86, 1.0, 0.11) if night else Color(1.0, 0.86, 0.5, 0.15)
	for i in 3:
		var start := size.x * (0.45 + 0.24 * i + 0.02 * sin(_time * 0.21))
		var end := start + size.x * (0.18 if i != 1 else 0.07)
		var offset := size.x * 0.58
		draw_colored_polygon(PackedVector2Array([
			Vector2(start, 0), Vector2(end, 0),
			Vector2(end - offset, size.y), Vector2(start - offset, size.y),
		]), light)


func _rain() -> void:
	for i in 36:
		var t := fposmod(_time * (0.29 + (i % 4) * 0.08) + i * 0.38, 1.0)
		var p := size * Vector2(fposmod(i * 0.69 - 0.12 * t, 1.0), t)
		draw_line(p, p + Vector2(-1, 10 + i % 12), Color(0.81, 0.95, 1, 0.26), 1.7, true)
