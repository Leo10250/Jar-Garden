class_name PlantAccents
extends Node2D


## Small, illustrated gestures in logical pixels, independent of the hitbox.
var trait_id: StringName
var favorite := false
var sparkling := false
var asleep := false
var luminous := false
var gardener := false
var reaction := 0.0
var friendship := 0.0
var compatible := false
var blush := false
var elapsed := 0.0
var radius := Vector2(36, 33)
var direction := 1.0


func animate(time: float, sleeping: bool, glow: bool, watering: bool, joy: float) -> void:
	elapsed = time
	asleep = sleeping
	luminous = glow
	gardener = watering
	reaction = joy
	queue_redraw()


func _draw() -> void:
	var anchor := Vector2(0, -radius.y)
	if compatible:
		draw_arc(Vector2.ZERO, maxf(radius.x, radius.y) + 8.0, 0.0, TAU, 40, Color("fff5ac"), 4.5, true)
	if blush:
		for side in [-1, 1]:
			draw_circle(Vector2(side * radius.x * 0.59, radius.y * 0.25), 6, Color(0.96, 0.38, 0.40, 0.6))
	if friendship > 0.0:
		var p := anchor + Vector2(6 * sin(elapsed * 4), -13 - (1.6 - friendship) * 20)
		var color := Color(0.99, 0.48, 0.54, minf(friendship * 2.5, 1.0))
		draw_circle(p + Vector2(-4, 0), 5, color)
		draw_circle(p + Vector2(4, 0), 5, color)
		draw_colored_polygon(PackedVector2Array([p + Vector2(-9, 1), p + Vector2(9, 1), p + Vector2(0, 11)]), color)
	if luminous:
		for i in range(6, 0, -1):
			draw_circle(Vector2.ZERO, 32 + i * 6, Color(0.57, 1.0, 0.76, 0.035 + sin(elapsed * 2.5) * 0.012))
	if asleep:
		for i in 2:
			var phase := fposmod(elapsed * 0.43 + i * 0.5, 1.0)
			var p := Vector2(radius.x * 0.52 + 5 * sin(phase * TAU), -10 - 38 * phase)
			draw_circle(p, 3 + phase * 5, Color(0.71, 0.92, 1.0, 0.45 * (1.0 - phase)))
			draw_arc(p, 3 + phase * 5, 0, TAU, 20, Color(1, 1, 1, 1.0 - phase), 1.6, true)
	if favorite:
		_star(anchor + Vector2(-radius.x * 0.62, 2), 7, Color("ffcb57"), 5)
	if trait_id == &"gold_dust":
		for offset in [Vector2(0.62, 0.4), Vector2(0.41, 0.54), Vector2(0.6, 0.63)]:
			draw_circle(offset * radius, 2.6, Color("cb792a"))
			draw_circle(offset * radius - Vector2(0.5, 0.5), 1.9, Color("ffe37e"))
	elif trait_id == &"dewdrop":
		var p := Vector2(radius.x * 0.62, -radius.y * 0.6)
		draw_circle(p, 7, Color("408ba9"))
		draw_circle(p, 5.5, Color("81e2f4"))
		draw_circle(p - Vector2(2, 2), 2.2, Color.WHITE)
	elif trait_id == &"star":
		_star(Vector2(0.58, -0.58) * radius, 9, Color("f89698"), 5)
	if sparkling or reaction > 0.0 or luminous:
		for i in 4:
			var angle := 0.6 + i * PI * 0.5 + elapsed * 0.48
			var p := Vector2.from_angle(angle) * (radius + Vector2(4, 3))
			var sparkle := 0.5 + 0.5 * sin(elapsed * 4.0 + i * 2.0)
			_star(p, 2 + 5 * sparkle, Color("fff5ac") if not luminous else Color("abfddc"), 4)
	if gardener:
		for i in 3:
			var t := fposmod(elapsed * 1.5 + float(i) / 3.0, 1.0)
			var p := Vector2(direction * (14 + 43 * t), 12 - sin(t * PI) * 15 + 15 * t)
			draw_circle(p, 2.8, Color(0.32, 0.76, 0.97, 1.0 - t))


func _star(center: Vector2, outer: float, color: Color, tips: int) -> void:
	var points := PackedVector2Array()
	for i in tips * 2:
		var angle := i * PI / tips - PI / 2
		points.append(center + Vector2.from_angle(angle) * outer * (1.0 if i % 2 == 0 else 0.41))
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, Color(0.52, 0.32, 0.14, 0.65), 1.1, true)
