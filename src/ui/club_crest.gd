class_name ClubCrest
extends Control
## Small original vector emblem. Deterministic from the existing club ID,
## initials and kit colors. No new assets, real team logos or RNG usage.

var primary := Color("173c40")
var secondary := Color("f2e4ce")
var initials := "B K"
var pattern := 0


static func for_team(team: TeamData) -> ClubCrest:
	var view := ClubCrest.new()
	view.primary = team.color1
	view.secondary = team.color2
	view.initials = team.short.to_upper().substr(0, 3)
	view.pattern = posmod(team.id, 3)
	view.custom_minimum_size = Vector2(66, 74)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.resized.connect(view.queue_redraw)
	return view


func _draw() -> void:
	var factor := minf(size.x / 66.0, size.y / 74.0)
	if factor <= 0.0:
		return
	draw_set_transform((size - Vector2(66, 74) * factor) * 0.5, 0.0, Vector2.ONE * factor)
	var outline := PackedVector2Array([Vector2(4, 4), Vector2(62, 4), Vector2(62, 40), Vector2(55, 55), Vector2(33, 70), Vector2(11, 55), Vector2(4, 40)])
	var inner := PackedVector2Array([Vector2(8, 8), Vector2(58, 8), Vector2(58, 39), Vector2(51, 52), Vector2(33, 65), Vector2(15, 52), Vector2(8, 39)])
	draw_colored_polygon(outline, Color("dad8ce"))
	draw_colored_polygon(inner, primary)
	match pattern:
		0:
			draw_colored_polygon(PackedVector2Array([Vector2(25, 8), Vector2(41, 8), Vector2(41, 59), Vector2(33, 65), Vector2(25, 59)]), secondary)
		1:
			draw_colored_polygon(PackedVector2Array([Vector2(8, 8), Vector2(24, 8), Vector2(58, 39), Vector2(51, 52), Vector2(8, 19)]), secondary)
		_:
			draw_colored_polygon(PackedVector2Array([Vector2(8, 17), Vector2(58, 17), Vector2(58, 26), Vector2(8, 26)]), secondary)
			draw_colored_polygon(PackedVector2Array([Vector2(12, 45), Vector2(54, 45), Vector2(51, 52), Vector2(15, 52)]), secondary)
	draw_rect(Rect2(8, 26, 50, 22), Color("17212c"))
	var font := ThemeDB.fallback_font
	var font_size := 15
	var width := font.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	while width > 46.0 and font_size > 10:
		font_size -= 1
		width = font.get_string_size(initials, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string(font, Vector2(33.0 - width * 0.5, 42), initials, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
