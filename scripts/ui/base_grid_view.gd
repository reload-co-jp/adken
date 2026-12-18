class_name BaseGridView
extends Control
## 拠点の建築グリッド描画とタップ入力。配置プレビューを表示する。

signal cell_tapped(cell: Vector2i)
signal preview_changed(cell: Vector2i)

var grid: BuildGrid
var show_roof := true
## 建築モード中に選択中のパーツ（"" なら非建築、"remove" なら撤去）
var tool_id := ""
var preview_cell: Vector2i = Vector2i(-1, -1)
var _tap := TapInput.new()

const GROUND := Color("#3d5a35")
const GROUND_LINE := Color("#4a6a40")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


func cell_size() -> float:
	return floorf(minf(size.x / grid.width, size.y / grid.height))


func origin() -> Vector2:
	return ((size - Vector2(grid.width, grid.height) * cell_size()) / 2.0).floor()


func cell_at(pos: Vector2) -> Vector2i:
	var local := (pos - origin()) / cell_size()
	return Vector2i(floori(local.x), floori(local.y))


func cell_rect(p: Vector2i) -> Rect2:
	var cs := cell_size()
	return Rect2(origin() + Vector2(p) * cs, Vector2(cs, cs))


func set_preview(cell: Vector2i) -> void:
	if cell != preview_cell:
		preview_cell = cell
		preview_changed.emit(cell)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if grid == null:
		return
	if _tap.handle(event):
		var c := cell_at(_tap.last_position)
		if grid.in_bounds(c):
			cell_tapped.emit(c)
		accept_event()
	elif event is InputEventMouseMotion and tool_id != "":
		# マウス: ホバーで配置プレビュー（タッチではタップ1回目がプレビュー）
		var c := cell_at((event as InputEventMouseMotion).position)
		if grid.in_bounds(c) and not DisplayServer.is_touchscreen_available():
			set_preview(c)


func _draw() -> void:
	if grid == null or cell_size() < 2.0:
		return
	var cs := cell_size()
	var font := UIKit.font()
	draw_rect(Rect2(origin(), Vector2(grid.width, grid.height) * cs), GROUND)
	for y in grid.height:
		for x in grid.width:
			var p := Vector2i(x, y)
			var r := cell_rect(p)
			draw_rect(r, GROUND_LINE, false, 1.0)
			var floor_id := grid.get_part("floor", p)
			if floor_id != "":
				draw_rect(r, _part_color(floor_id))
				draw_rect(r, Color(0, 0, 0, 0.15), false, 1.0)
			var wall_id := grid.get_part("wall", p)
			if wall_id == "wall":
				draw_rect(r.grow(-cs * 0.06), _part_color(wall_id))
			elif wall_id == "door":
				draw_rect(r.grow(-cs * 0.06), _part_color("wall").darkened(0.3))
				draw_rect(r.grow(-cs * 0.22), _part_color(wall_id))
				_glyph(font, r, _part_glyph(wall_id), Color.BLACK)
			var obj_id := grid.get_part("object", p)
			if obj_id != "":
				draw_rect(r.grow(-cs * 0.14), _part_color(obj_id))
				draw_rect(r.grow(-cs * 0.14), Color(0, 0, 0, 0.5), false, 2.0)
				_glyph(font, r, _part_glyph(obj_id), Color.BLACK)
	if show_roof:
		for p: Vector2i in grid.layers["roof"]:
			var r := cell_rect(p)
			draw_rect(r, Color(_part_color("roof"), 0.75))
			draw_line(r.position, r.end, Color(0, 0, 0, 0.25), 2.0)
	if tool_id != "" and grid.in_bounds(preview_cell):
		_draw_preview()


func _draw_preview() -> void:
	var r := cell_rect(preview_cell)
	var ok: bool
	if tool_id == "remove":
		ok = grid.validate_remove(preview_cell) == ""
		draw_rect(r, Color(UIKit.COLOR_DANGER, 0.45))
	else:
		ok = GameState.can_place(tool_id, preview_cell) == ""
		var col := _part_color(tool_id)
		draw_rect(r.grow(-cell_size() * 0.1), Color(col, 0.7))
		draw_rect(r, Color(UIKit.COLOR_OK if ok else UIKit.COLOR_DANGER, 0.35))
	draw_rect(r, UIKit.COLOR_OK if ok else UIKit.COLOR_DANGER, false, 3.0)
	if not ok:
		draw_line(r.position, r.end, UIKit.COLOR_DANGER, 3.0)
		draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), UIKit.COLOR_DANGER, 3.0)


func _part_color(id: String) -> Color:
	return Color(str(GameData.get_building_part(id).get("color", "#888888")))


func _part_glyph(id: String) -> String:
	return str(GameData.get_building_part(id).get("glyph", ""))


func _glyph(font: Font, r: Rect2, text: String, color: Color) -> void:
	if text == "":
		return
	var fs := int(r.size.y * 0.55)
	if fs <= 0:
		return
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pos := r.get_center() + Vector2(-ts.x / 2.0, font.get_ascent(fs) / 2.0 - font.get_descent(fs) / 2.0)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
