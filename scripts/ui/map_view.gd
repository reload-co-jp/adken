class_name MapView
extends Control
## 探索マップの描画とタップ入力。ゲーム状態は ExplorationRun から読み取るだけ。

signal cell_tapped(cell: Vector2i)


var run: ExplorationRun
var hover_cell: Vector2i = Vector2i(-1, -1)
var path_preview: Array[Vector2i] = []
var _tap := TapInput.new()
var _player_anim := PlayerAnimator.new()
## 最後に描画へ反映した主人公の位置。差分から移動アニメを起こす。
var _shown_player_pos: Vector2i
## 画像パス -> Texture2D（読み込めなければ null）
var _textures: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)
	if run != null:
		_shown_player_pos = run.player_pos
		run.player_acted.connect(_on_player_acted)
		run.player_damaged.connect(func(_amount: int) -> void: _player_anim.play("hurt"))
		run.player_died.connect(func() -> void: _player_anim.play("down"))


func _process(delta: float) -> void:
	if run == null:
		return
	if run.player_pos != _shown_player_pos:
		_player_anim.on_move(run.player_pos - _shown_player_pos)
		_shown_player_pos = run.player_pos
	if _player_anim.update(delta):
		queue_redraw()


func _on_player_acted(_kind: String, target: Vector2i) -> void:
	_player_anim.face(target - run.player_pos)
	_player_anim.play("attack")


func cell_size() -> float:
	if run == null:
		return 32.0
	return floorf(minf(size.x / run.map.width, size.y / run.map.height))


func origin() -> Vector2:
	var cs := cell_size()
	return ((size - Vector2(run.map.width, run.map.height) * cs) / 2.0).floor()


func cell_at(pos: Vector2) -> Vector2i:
	var cs := cell_size()
	var local := (pos - origin()) / cs
	return Vector2i(floori(local.x), floori(local.y))


func cell_rect(p: Vector2i) -> Rect2:
	var cs := cell_size()
	return Rect2(origin() + Vector2(p) * cs, Vector2(cs, cs))


func _gui_input(event: InputEvent) -> void:
	if run == null:
		return
	if _tap.handle(event):
		var c := cell_at(_tap.last_position)
		if run.map.in_bounds(c):
			cell_tapped.emit(c)
		accept_event()
	elif TapInput.is_pointer_motion(event):
		var c := cell_at((event as InputEventMouse).position) if event is InputEventMouse else hover_cell
		if c != hover_cell:
			hover_cell = c
			queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		hover_cell = Vector2i(-1, -1)
		queue_redraw()


func _draw() -> void:
	if run == null or cell_size() < 2.0:
		return
	var m := run.map
	var cs := cell_size()
	draw_rect(Rect2(origin(), Vector2(m.width, m.height) * cs), Color(str(run.city.get("background", "#000000"))))
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			if not m.is_explored(p):
				continue
			var r := cell_rect(p)
			var def := m.tile_def(p)
			var col := Color(str(def.get("color", "#333333")))
			var sprite := _tile_sprite(p, def)
			if sprite != null:
				draw_rect(r, col)
				draw_texture_rect(sprite, r, false)
			else:
				draw_rect(r.grow(-1), col)
			_draw_tile_detail(p, r, def, sprite != null)
			if m.objects.has(p):
				_draw_object(p, r)
			if not run.is_visible(p):
				draw_rect(r, Color(0, 0, 0, 0.5))
	for p in path_preview:
		draw_rect(cell_rect(p).grow(-cs * 0.35), Color(UIKit.COLOR_ACCENT, 0.5))
	for e in run.enemies:
		if e.is_alive() and run.is_visible(e.pos):
			_draw_enemy(e)
	_draw_player()
	draw_rect(Rect2(origin(), Vector2(m.width, m.height) * cs), Color(UIKit.COLOR_ACCENT, 0.35), false, 2.0)
	if m.in_bounds(hover_cell):
		draw_rect(cell_rect(hover_cell), Color(1, 1, 1, 0.8), false, 2.0)


func _draw_player() -> void:
	# 体の高さをマスの高さに合わせ、足元をマス下端中央に置く（武器や効果ははみ出してよい）
	var r := cell_rect(run.player_pos)
	var k := r.size.y / PlayerAnimator.BODY_HEIGHT
	var foot := Vector2(r.get_center().x, r.end.y) + _player_anim.offset_cells() * r.size
	var flip := -1.0 if _player_anim.flipped() else 1.0
	draw_set_transform(foot, 0.0, Vector2(flip, 1.0))
	draw_texture_rect_region(PlayerAnimator.TEXTURE, Rect2(-PlayerAnimator.ANCHOR * k, PlayerAnimator.FRAME_SIZE * k), _player_anim.frame_region(), _player_anim.modulate())
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 位置から決まる擬似乱数（描画のばらつき用）
static func _cell_hash(p: Vector2i) -> int:
	return absi((p.x * 73856093) ^ (p.y * 19349663))


func _texture(path: String) -> Texture2D:
	if not _textures.has(path):
		_textures[path] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _textures[path]


## 地形定義の "sprites" から位置ごとに 1 枚選ぶ。未設定なら null（色で描く）。
func _tile_sprite(p: Vector2i, def: Dictionary) -> Texture2D:
	var sprites: Array = def.get("sprites", [])
	if sprites.is_empty():
		return null
	return _texture(str(sprites[_cell_hash(p) % sprites.size()]))


func _draw_tile_detail(p: Vector2i, r: Rect2, def: Dictionary, has_sprite: bool) -> void:
	var tile := run.map.get_tile(p)
	if tile == "wall" and def.has("accent") and not has_sprite:
		# 秋葉原: 通路に面したビル壁にネオン看板を灯す（位置から決まる擬似乱数）
		var hash_v := _cell_hash(p) % 5
		if hash_v < 2:
			for d in DungeonMap.DIRS:
				if run.map.is_terrain_passable(p + d):
					var accent := Color(str(def["accent"]))
					if hash_v == 1:
						accent = Color("#ff4fd8")
					var sign_rect := Rect2(r.position + r.size * 0.2, r.size * 0.6)
					draw_rect(sign_rect, Color(accent, 0.35))
					draw_rect(sign_rect, accent, false, 2.0)
					break
	elif run.map.conveyors.has(p):
		var dir := Vector2(run.map.conveyors[p] as Vector2i)
		var c := r.get_center()
		var s := r.size.x * 0.3
		var perp := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([c + dir * s, c - dir * s + perp * s, c - dir * s - perp * s]), Color("#8ff4ff", 0.85 if has_sprite else 1.0))
	elif def.has("glyph") and not has_sprite:
		_draw_glyph(UIKit.font(), r, str(def["glyph"]), Color(1, 1, 1, 0.85), 0.5)


func _draw_object(p: Vector2i, r: Rect2) -> void:
	var node: Dictionary = GameData.resource_nodes.get(run.map.objects[p], {})
	var sprite := _texture(str(node["sprite"])) if node.has("sprite") else null
	if sprite != null:
		# 縦横比を保ってマス内に収め、下端に揃える
		var area := r.grow(-r.size.x * 0.06)
		var k := minf(area.size.x / sprite.get_width(), area.size.y / sprite.get_height())
		var size_px := sprite.get_size() * k
		draw_texture_rect(sprite, Rect2(Vector2(area.get_center().x - size_px.x / 2.0, area.end.y - size_px.y), size_px), false)
		return
	var inner := r.grow(-r.size.x * 0.12)
	draw_rect(inner, Color(str(node.get("color", "#888888"))))
	draw_rect(inner, Color(0, 0, 0, 0.6), false, 2.0)
	_draw_glyph(UIKit.font(), r, str(node.get("glyph", "?")), Color.WHITE, 0.48)


func _draw_enemy(e: EnemyState) -> void:
	var r := cell_rect(e.pos)
	var d := e.def()
	var radius := r.size.x * (0.46 if int(d.get("speed", 1)) > 1 else 0.38)
	draw_circle(r.get_center(), radius, Color(str(d.get("color", "#ff0000"))))
	draw_circle(r.get_center(), radius, Color.BLACK, false, 2.0)
	_draw_glyph(UIKit.font(), r, str(d.get("glyph", "敵")), Color.BLACK, 0.45)
	var max_hp := maxi(1, int(d.get("hp", 1)))
	var bar := Rect2(r.position + Vector2(r.size.x * 0.1, r.size.y * 0.04), Vector2(r.size.x * 0.8, maxf(3.0, r.size.y * 0.08)))
	draw_rect(bar, Color(0, 0, 0, 0.7))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(e.hp) / max_hp, bar.size.y)), UIKit.COLOR_DANGER)


func _draw_glyph(font: Font, r: Rect2, text: String, color: Color, scale: float) -> void:
	var fs := int(r.size.y * scale)
	if fs <= 0:
		return
	var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pos := r.get_center() + Vector2(-ts.x / 2.0, font.get_ascent(fs) / 2.0 - font.get_descent(fs) / 2.0)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
