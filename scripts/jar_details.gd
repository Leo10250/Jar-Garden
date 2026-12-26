class_name JarDetails
extends Control


## The rim stays outside the playable bounds. Hearts use exactly the
## simulator's eligible pairs and saved positions, never Area2D overlaps.
var decoration: int = 0
var moss_glass := false
var pairs: Array[Dictionary] = []
var show_hearts := true
var _time := 0.0
var _burst_left := 0.0
var _burst_at := Vector2.ZERO
var expect_visitor := false
var _preview: JarDefinition
@onready var plant_bounds: Control = get_node_or_null("../PlantBounds")


static func preview(jar: JarDefinition) -> JarDetails:
	var miniature := JarDetails.new()
	miniature._preview = jar
	miniature.custom_minimum_size = Vector2(108, 92)
	miniature.mouse_filter = Control.MOUSE_FILTER_IGNORE
	miniature.set_process(false)
	return miniature


func celebrate(center: Vector2) -> void:
	_burst_at = center
	_burst_left = 2.5


func _process(delta: float) -> void:
	_burst_left = maxf(0.0, _burst_left - delta)
	_time += delta
	queue_redraw()


func _draw() -> void:
	if not is_node_ready():
		return
	if _preview != null:
		_draw_miniature()
		return
	# Short curved glints leave the creatures and their markings unobscured.
	var reflection := Color(0.94, 1, 1, 0.36)
	var x := size.x * 0.048
	draw_line(Vector2(x, size.y * 0.18), Vector2(x, size.y * 0.39), reflection, 10, true)
	for y in [0.18, 0.39, 0.43]:
		draw_circle(Vector2(x, size.y * y), 5, reflection)
	_pollen()
	# A second inner reflection gives the heavy glass foot some depth.
	draw_line(Vector2(80, size.y - 13), Vector2(size.x - 80, size.y - 13), reflection, 7, true)
	var corner := Vector2(size.x - 84, size.y - 84)
	draw_arc(corner, 62, 0.05, 1.25, 16, reflection, 6, true)
	if moss_glass:
		_moss_border(size.x * 0.12, size.x * 0.88, size.y * 0.966, 17, 1.0)
	if decoration > 0:
		_garland(size, 3)
	if not show_hearts:
		return
	for pair in pairs:
		var midpoint: Vector2 = (pair.first.position_normalized + pair.second.position_normalized) * 0.5
		var p := plant_bounds.position + plant_bounds.size * midpoint
		if pair.fraction > 0.03:
			var r: float = 4.0 + pair.fraction * 6.0
			draw_circle(p, r + 5.0 + 1.5 * cos(_time * 3), Color(1, 0.94, 0.53, 0.32))
			draw_circle(p, r, Color("ffed98"))
			draw_circle(p - Vector2(1, 2), r * 0.52, Color("fffdec"))
			if pair.fraction > 0.5:
				_leaf(p + Vector2(5, -r), -0.5, 7)
		p.y -= 53.0 + sin(_time * 3.1) * 3.0
		_heart(p, pair.fraction)


func _pollen() -> void:
	for i in 18:
		var phase := fposmod(_time * (0.029 + i % 4 * 0.008) + i * 0.618, 1.0)
		var drift := sin(_time * 0.54 + i * 2.9) * 15
		var p := Vector2(size.x * (0.1 + fposmod(i * 0.283, 0.8)) + drift, size.y * (0.85 - phase * 0.70))
		var brightness := sin(PI * phase) * (0.36 + 0.26 * cos(_time + i))
		draw_circle(p, 5.0, Color(1, 0.95, 0.57, brightness * 0.2))
		draw_circle(p, 1.7 + i % 3 * 0.4, Color(1, 1, 0.83, brightness))
	if not show_hearts:
		return
	if expect_visitor:
		var point := Vector2(size.x * 0.5, size.y * 0.21 + sin(_time * 2) * 6.0)
		for i in 7:
			var angle := i * TAU / 7.0 + _time
			var pos := point + Vector2.from_angle(angle) * (13.0 + 6 * cos(_time * 2.0))
			draw_circle(pos, 3.2, Color("fff4af"))
	if _burst_left > 0.0:
		var start := plant_bounds.position + plant_bounds.size * _burst_at
		var t := 1.0 - _burst_left / 2.5
		for i in 16:
			var angle := TAU * i / 16.0
			var at := start + Vector2.from_angle(angle) * (25 + 105 * sin(t * 1.5)) + Vector2(0, t * t * 60)
			var tint := Color("fff59b") if i % 2 == 0 else Color("fffdea")
			tint.a = 1.0 - t
			draw_line(at - Vector2(6, 0), at + Vector2(6, 0), tint, 2, true)
			draw_line(at - Vector2(0, 7), at + Vector2(0, 7), tint, 3, true)


func _draw_miniature() -> void:
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(_preview.glass_fill_color, 0.7)
	frame.border_color = _preview.glass_border_color.darkened(0.44)
	frame.set_corner_radius_all(14)
	frame.set_border_width_all(3)
	var center := size * 0.5
	var width := 70 if _preview.moss_trim else 56
	var left := center.x - width * 0.5
	draw_style_box(frame, Rect2(left, center.y - 32, width, 71))
	frame.set_corner_radius_all(6)
	draw_style_box(frame, Rect2(left - 4, center.y - 38, width + 8, 14))
	draw_line(Vector2(left + 10, center.y - 18), Vector2(left + 10, center.y + 5), Color.WHITE, 5, true)
	if decoration > 0:
		draw_set_transform(Vector2(left, center.y - 26), 0.0, Vector2(0.46, 0.46))
		_garland(Vector2(width / 0.46, 100), 1)
		draw_set_transform(Vector2.ZERO)
	if _preview.moss_trim:
		_moss_border(left + 9, left + width - 9, center.y + 29, 5, 0.55)


func _moss_border(left: float, right: float, y: float, count: int, factor: float) -> void:
	var stem := PackedVector2Array()
	for i in count:
		var p := Vector2(lerpf(left, right, i / float(count - 1)), y + 4 * factor * sin(i * 1.7))
		stem.append(p)
	draw_polyline(stem, Color("497256"), 3.5 * factor, true)
	for i in count:
		var side := 1 if i % 2 == 0 else -1
		_leaf(stem[i] + Vector2(4, side * 5) * factor, side * 0.65, 13.0 * factor)
		if i % 4 == 1:
			draw_circle(stem[i] + Vector2(-4, -5) * factor, 5 * factor, Color("f5ce6b"))
			draw_circle(stem[i] + Vector2(-7, -9) * factor, 4 * factor, Color("fff6b7"))


func _heart(p: Vector2, progress: float) -> void:
	var outline := PackedVector2Array()
	for step in 41:
		var a := TAU * step / 40
		var x := 16.0 * sin(a) * sin(a) * sin(a)
		var y := -13 * cos(a) + 5 * cos(2 * a) + 2 * cos(3 * a) + cos(4 * a)
		outline.append(p + Vector2(x, y) * 0.72)
	draw_circle(p, 17, Color(1, 0.97, 0.86, 0.93))
	draw_colored_polygon(outline, Color("ef786f"))
	draw_polyline(outline, Color("a8484b"), 1.6, true)
	if progress > 0.0:
		draw_arc(p, 17, -PI / 2, TAU * progress - PI / 2, 36, Color("398168"), 3.0, true)


func _garland(area: Vector2, repeats: int) -> void:
	var cord := PackedVector2Array()
	for i in 65:
		var t := i / 64.0
		cord.append(Vector2(area.x * t, area.y * 0.106 + 19.0 * absf(sin(t * PI * repeats))))
	draw_polyline(cord, Color("765639"), 3.0, true)
	draw_polyline(cord, Color("edcc87"), 1.2, true)
	for i in range(2, 64, 5 if repeats == 3 else 17):
		var p := cord[i]
		var sway := sin(_time * 1.8 + i) * 2.0
		match decoration:
			1:
				_leaf(p + Vector2(8, 1), 0.8, 13)
				for petal in 6:
					draw_circle(p + Vector2.from_angle(petal * PI / 3.0) * 7, 5.5, Color("fff9e2"))
				draw_circle(p, 5.0, Color("ebaf46"))
			2:
				var light := p + Vector2(sway, 14.0 + 4 * cos(i))
				draw_line(p, light, Color("745239"), 2, true)
				draw_circle(light, 17 + sway, Color(1, 0.75, 0.28, 0.19))
				draw_circle(light, 9, Color("cc7139"))
				draw_circle(light, 7.4, Color("ffcf5e"))
				draw_circle(light, 4, Color("fffbca"))
			3:
				var star := PackedVector2Array()
				var center := p + Vector2(sway, 14 + 6 * cos(i))
				draw_line(p, center, Color("8a6781"), 2, true)
				for point in 10:
					star.append(center + Vector2.from_angle(point * PI / 5.0 - PI / 2) * (11 if point % 2 == 0 else 5))
				draw_colored_polygon(star, Color("fff4b6").lerp(Color("ffca79"), 0.5 + sway * 0.25))
				star.append(star[0])
				draw_polyline(star, Color("976283"), 1.6, true)


func _leaf(center: Vector2, angle: float, radius: float) -> void:
	var points := PackedVector2Array()
	for i in 18:
		var v := Vector2.from_angle(TAU * i / 18.0) * Vector2(radius, radius * 0.55)
		points.append(center + v.rotated(angle))
	draw_colored_polygon(points, Color("669369"))
	var tip := Vector2.from_angle(angle) * radius * 0.8
	draw_line(center - tip, center + tip, Color("cadd8e"), 1.4, true)
