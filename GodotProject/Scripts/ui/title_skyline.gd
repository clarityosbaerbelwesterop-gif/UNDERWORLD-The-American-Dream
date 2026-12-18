## Title artwork in reference canvas coordinates. Draw once, redraw on resize.
extends Control

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)

func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 351427
	var horizon := size.y * 0.69
	var sun := Vector2(size.x * 0.746, horizon - 244.0)
	var sky := Gradient.new()
	sky.offsets = PackedFloat32Array([0.0, 0.36, 0.64, 0.86, 1.0])
	sky.colors = PackedColorArray([Color("171723"), Color("92545a"), Color("f6a269"), Color("391f29"), Color("100e18")])
	for i in 480:
		var t := i / 480.0
		draw_rect(Rect2(0.0, size.y * t, size.x, size.y / 480.0 + 1.0), sky.sample(t))
	for i in range(32, 0, -1):
		draw_circle(sun, 126.0 + i * 11.0, Color(1, 0.54, 0.23, 0.018))
	draw_circle(sun, 128, Color("ffdda2"), true, -1.0, true)
	for i in 36:
		var x := rng.randf_range(0.0, size.x)
		var y := rng.randf_range(120.0, horizon)
		draw_line(Vector2(x, y), Vector2(x + rng.randf_range(40, 400), y - 5.0), Color(0.98, 0.56, 0.41, 0.09), rng.randf_range(1.0, 5.5))
	for depth in 3:
		var ridge := PackedVector2Array([Vector2(0, size.y)])
		var x := 0.0
		while x < size.x + 45.0:
			var y := horizon - 78.0 + 43 * depth + 25 * sin(x * 0.009 + depth) + 18 * cos(x * 0.021)
			ridge.append(Vector2(x, y + rng.randf_range(-9, 9)))
			x += 34.0
		ridge.append(Vector2(x, size.y))
		draw_colored_polygon(ridge, [Color("ba6860"), Color("95515b"), Color("6a3b4b")][depth])
	for depth in 3:
		_city(rng, horizon, depth)
	var ink := Color("110f19")
	for pole in [Vector2(size.x * 0.61, horizon + 32.0), Vector2(size.x * 0.93, horizon - 195.0)]:
		draw_line(pole, Vector2(pole.x, size.y), ink, 11)
		for dy in [14, 46]:
			draw_line(pole + Vector2(-50, dy), pole + Vector2(50, dy), ink, 7)
			for dx in [-42, -18, 18, 42]:
				draw_rect(Rect2(pole + Vector2(dx - 3, dy - 10), Vector2(6, 10)), ink)
	for offset in [-42, 18, 42]:
		var wire := PackedVector2Array()
		for i in 65:
			var t := i / 64.0
			var sag: float = (140 + offset) * 4 * t * (1.0 - t)
			wire.append(Vector2(size.x * (0.61 + t * 0.32) + offset, horizon + 36 - 227 * t + sag))
		wire.append(Vector2(size.x, horizon - 250 + offset * 0.7))
		draw_polyline(wire, ink, 2.2, true)
	# Keep menu contrast independent of the skyline and of window aspect ratio.
	for i in 320:
		var opacity := 0.95 * (1.0 - smoothstep(0.14, 0.74, i / 320.0))
		draw_rect(Rect2(size.x * i / 320.0, 0, size.x / 320.0 + 0.1, size.y), Color(0.043, 0.046, 0.071, opacity))

func _city(rng: RandomNumberGenerator, horizon: float, depth: int) -> void:
	var x := -5.0
	var ink: Color = [Color("57303f"), Color("301f2f"), Color("14121e")][depth]
	while x < size.x:
		var width := rng.randf_range(27.0, 92.0) * (1.0 + 0.4 * depth)
		var height := rng.randf_range(32.0, 140.0)
		if depth == 0 and absf(x / size.x - 0.81) < 0.1:
			height += rng.randf_range(44.0, 213.0)
		var roof := horizon - height + depth * 107.0
		draw_rect(Rect2(x, roof, width, size.y - roof), ink)
		draw_rect(Rect2(x + width * 0.25, roof - 8, width * 0.48, 9), ink)
		if rng.randf() < 0.31:
			var mast := Vector2(x + width * 0.58, roof - rng.randf_range(18, 72))
			draw_line(mast, Vector2(mast.x, roof), ink, 2)
			draw_circle(mast, 2.4, Color("fc6945"))
		for row in range(9, int(height), 13):
			for column in range(6, int(width) - 6, 11):
				if rng.randf() < 0.18:
					draw_rect(Rect2(x + column, roof + row, 5, 4), Color(1.0, 0.64, 0.32, rng.randf_range(0.1, 0.7)))
		x += width + rng.randf_range(1.0, 6.0)
