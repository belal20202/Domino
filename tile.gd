extends Button
var a := 0
var b := 0
var flat_side := false # أفقي على الطاولة
const DOTS = [[], [4], [0, 8], [0, 4, 8], [0, 2, 6, 8], [0, 2, 4, 6, 8], [0, 2, 3, 5, 6, 8]]

func setup(x: int, y: int, horizontal: bool, s := 44.0):
	a = x
	b = y
	flat_side = horizontal
	custom_minimum_size = Vector2(s * 2, s) if horizontal else Vector2(s, s * 2)
	flat = true
	return self

func _draw():
	var box := StyleBoxFlat.new()
	box.bg_color = Color("8d8776") if disabled and not flat_side else Color("f6ecd4")
	box.border_color = Color("d4a64a")
	box.set_border_width_all(3)
	box.set_corner_radius_all(10)
	box.shadow_color = Color(0, 0, 0, 0.4)
	box.shadow_size = 3
	box.shadow_offset = Vector2(2, 4)
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	var s: float = min(size.x, size.y)
	var second := Vector2(s, 0) if flat_side else Vector2(0, s)
	draw_line(second + Vector2(4, 0), second + (Vector2(4, s) if flat_side else Vector2(s - 4, 0)), Color("333333"), 2)
	for half in 2:
		for d in DOTS[a if half == 0 else b]:
			draw_circle(second * half + Vector2(d % 3 + 1, d / 3 + 1) * s / 4.0, s * 0.08, Color("1c1c1c"))
