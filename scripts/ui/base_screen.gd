extends Control
## 拠点画面。建築・保管庫・製作・出発（街選択）への導線を持つ。

signal navigate(target: String)

var grid_view: BaseGridView
var _status: Label
var _materials: Label
var _palette_box: Control
var _palette: HBoxContainer
var _build_button: Button
var _roof_button: Button
var _part_buttons: Dictionary = {}


func _ready() -> void:
	_build_ui()
	GameState.changed.connect(_refresh)
	GameState.toast.connect(_set_status)
	_refresh()
	_set_status("ようこそ拠点へ。素材を集めて家を建てよう")


func _exit_tree() -> void:
	if GameState.changed.is_connected(_refresh):
		GameState.changed.disconnect(_refresh)
	if GameState.toast.is_connected(_set_status):
		GameState.toast.disconnect(_set_status)


func _build_ui() -> void:
	var root := UIKit.vbox(8)
	var wrapper := UIKit.margin(root, 12)
	wrapper.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wrapper)

	var top := UIKit.hbox()
	var title := UIKit.label("拠点", 34, UIKit.COLOR_ACCENT)
	top.add_child(title)
	_materials = UIKit.label("", 20, UIKit.COLOR_TEXT, true)
	_materials.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_materials)
	top.add_child(UIKit.button("設定", _open_settings, 110))
	root.add_child(top)

	grid_view = BaseGridView.new()
	grid_view.grid = GameState.build
	grid_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_view.cell_tapped.connect(_on_cell_tapped)
	grid_view.preview_changed.connect(_on_preview_changed)
	root.add_child(grid_view)

	_status = UIKit.label("", 22, UIKit.COLOR_MUTED, true)
	_status.custom_minimum_size = Vector2(0, 60)
	root.add_child(_status)

	# 建築パレット（建築モード時のみ表示）
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 96)
	scroll.visible = false
	_palette_box = scroll
	_palette = UIKit.hbox(8)
	scroll.add_child(_palette)
	for part_id in GameData.building_part_order:
		var part := GameData.get_building_part(part_id)
		var b := UIKit.button("%s\n%s" % [part["name"], GameData.format_cost(part.get("cost", {}))], _select_tool.bind(part_id), 130)
		b.toggle_mode = true
		b.add_theme_font_size_override("font_size", 18)
		_part_buttons[part_id] = b
		_palette.add_child(b)
	var remove_btn := UIKit.button("撤去", _select_tool.bind("remove"), 110)
	remove_btn.toggle_mode = true
	_part_buttons["remove"] = remove_btn
	_palette.add_child(remove_btn)
	_roof_button = UIKit.button("屋根:表示", _toggle_roof, 130)
	_roof_button.add_theme_font_size_override("font_size", 18)
	_palette.add_child(_roof_button)
	root.add_child(scroll)

	var bottom := UIKit.hbox(8)
	_build_button = UIKit.button("建築", _toggle_build_mode)
	_build_button.toggle_mode = true
	var storage_btn := UIKit.button("保管庫", _open_storage)
	var craft_btn := UIKit.button("製作", _open_craft)
	var go_btn := UIKit.button("出発", func() -> void: navigate.emit("city_select"))
	go_btn.add_theme_color_override("font_color", UIKit.COLOR_ACCENT)
	for b: Button in [_build_button, storage_btn, craft_btn, go_btn]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom.add_child(b)
	root.add_child(bottom)


func _refresh() -> void:
	var parts: PackedStringArray = []
	for entry in GameState.storage.sorted_entries():
		parts.append("%s%d" % [GameData.item_name(entry["id"]), int(entry["count"])])
	_materials.text = "保管: " + ("  ".join(parts) if not parts.is_empty() else "なし")
	grid_view.queue_redraw()


func _set_status(text: String) -> void:
	_status.text = text


# --- 建築モード ---------------------------------------------------------------

func _toggle_build_mode() -> void:
	var on := _build_button.button_pressed
	_palette_box.visible = on
	if on:
		_select_tool("floor")
		_set_status("パーツを選び、マスをタップでプレビュー → 同じマスを再タップで設置")
	else:
		grid_view.tool_id = ""
		grid_view.set_preview(Vector2i(-1, -1))
		_set_status("建築モード終了")
	grid_view.queue_redraw()


func _select_tool(tool_id: String) -> void:
	grid_view.tool_id = tool_id
	for id: String in _part_buttons:
		(_part_buttons[id] as Button).set_pressed_no_signal(id == tool_id)
	_on_preview_changed(grid_view.preview_cell)
	grid_view.queue_redraw()


func _toggle_roof() -> void:
	grid_view.show_roof = not grid_view.show_roof
	_roof_button.text = "屋根:表示" if grid_view.show_roof else "屋根:非表示"
	grid_view.queue_redraw()


func _on_preview_changed(cell: Vector2i) -> void:
	if grid_view.tool_id == "" or not GameState.build.in_bounds(cell):
		return
	if grid_view.tool_id == "remove":
		var target := GameState.build.removable_at(cell)
		_set_status("撤去: %s" % (GameData.get_building_part(target["part"]).get("name", "") if not target.is_empty() else "なし"))
		return
	var err := GameState.can_place(grid_view.tool_id, cell)
	var name := str(GameData.get_building_part(grid_view.tool_id).get("name", ""))
	_set_status("%s: %s" % [name, "設置できる（もう一度タップで設置）" if err == "" else "設置不可 - " + err])


func _on_cell_tapped(cell: Vector2i) -> void:
	if grid_view.tool_id == "":
		_inspect(cell)
		return
	if cell != grid_view.preview_cell:
		grid_view.set_preview(cell)
		return
	var err: String
	if grid_view.tool_id == "remove":
		err = GameState.remove_building(cell)
	else:
		err = GameState.place_building(grid_view.tool_id, cell)
		if err == "":
			_set_status("%sを設置" % GameData.get_building_part(grid_view.tool_id).get("name", ""))
	if err != "":
		_set_status("できない: " + err)
	else:
		SaveManager.save_base()
	grid_view.queue_redraw()


## 非建築モードでのタップ: 設備を開く。
func _inspect(cell: Vector2i) -> void:
	var obj := GameState.build.get_part("object", cell)
	match obj:
		"workbench":
			_open_craft()
		"chest":
			_open_storage()
		"":
			_set_status("「建築」で家を建てる。「出発」で探索へ")
		_:
			_set_status(str(GameData.get_building_part(obj).get("name", "")))


# --- 保管庫 -------------------------------------------------------------------

func _open_storage() -> void:
	var modal := UIKit.modal(self, "保管庫と持ち物")
	_fill_storage(modal["content"])


func _fill_storage(content: VBoxContainer) -> void:
	for child in content.get_children():
		child.queue_free()
	content.add_child(UIKit.label("持ち物（探索に持っていく / %d枠）" % GameState.carry.capacity, 26, UIKit.COLOR_ACCENT))
	content.add_child(UIKit.label("死亡すると持ち物はすべて失う。保管庫の素材は失われない。", 20, UIKit.COLOR_MUTED, true))
	for i in GameState.carry.capacity:
		var slot := GameState.carry.slots[i]
		if slot.is_empty():
			continue
		var row := UIKit.hbox()
		row.add_child(UIKit.item_icon(slot["id"]))
		var l := UIKit.label("%s ×%d" % [GameData.item_name(slot["id"]), int(slot["count"])])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var index := i
		row.add_child(UIKit.button("しまう", func() -> void:
			GameState.put_away(index)
			SaveManager.save_base()
			_fill_storage(content), 130))
		content.add_child(row)
	if GameState.carry.is_empty():
		content.add_child(UIKit.label("（なし）", 22, UIKit.COLOR_MUTED))

	content.add_child(HSeparator.new())
	content.add_child(UIKit.label("保管庫", 26, UIKit.COLOR_ACCENT))
	var entries := GameState.storage.sorted_entries()
	if entries.is_empty():
		content.add_child(UIKit.label("（空）", 22, UIKit.COLOR_MUTED))
	for entry in entries:
		var id := str(entry["id"])
		var row := UIKit.hbox()
		row.add_child(UIKit.item_icon(id))
		var l := UIKit.label("%s ×%d" % [GameData.item_name(id), int(entry["count"])])
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var out_btn := UIKit.button("持ち出す", func() -> void:
			if GameState.carry_out(id, 1) == 0:
				_set_status("持ち物がいっぱい")
			SaveManager.save_base()
			_fill_storage(content), 150)
		out_btn.disabled = not GameState.carry.can_add(id, 1)
		row.add_child(out_btn)
		content.add_child(row)


# --- 製作 ---------------------------------------------------------------------

func _open_craft() -> void:
	var modal := UIKit.modal(self, "製作（作業台）")
	_fill_craft(modal["content"])


func _fill_craft(content: VBoxContainer) -> void:
	for child in content.get_children():
		child.queue_free()
	if not GameState.build.has_facility("workbench"):
		content.add_child(UIKit.label("作業台がない。建築モードで床を敷き、作業台（%s）を設置しよう。" % GameData.format_cost(GameData.get_building_part("workbench").get("cost", {})), 24, UIKit.COLOR_DANGER, true))
	content.add_child(UIKit.label("製作した道具は保管庫に入る。「保管庫」から持ち出して探索に使う。", 20, UIKit.COLOR_MUTED, true))
	for recipe: Dictionary in GameData.tool_recipes:
		var rid := str(recipe["id"])
		var result_id := str(recipe["result"])
		var row := UIKit.hbox()
		row.add_child(UIKit.item_icon(result_id))
		var info := UIKit.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UIKit.label("%s（保管 %d）" % [GameData.item_name(result_id), GameState.storage.count_of(result_id)], 26))
		info.add_child(UIKit.label(GameData.format_cost(recipe.get("cost", {})), 20, UIKit.COLOR_MUTED))
		row.add_child(info)
		var b := UIKit.button("製作", func() -> void:
			var err := GameState.craft(rid)
			_set_status("%sを製作" % GameData.item_name(result_id) if err == "" else "製作できない: " + err)
			SaveManager.save_base()
			_fill_craft(content), 130)
		b.disabled = GameState.can_craft(rid) != ""
		row.add_child(b)
		content.add_child(row)


# --- 設定（セーブのエクスポート・インポート・初期化） -------------------------

func _open_settings() -> void:
	var modal := UIKit.modal(self, "設定・セーブ")
	var content: VBoxContainer = modal["content"]
	var s := GameState.stats
	content.add_child(UIKit.label("探索 %d回 / 帰還 %d回 / 死亡 %d回" % [int(s["runs"]), int(s["returns"]), int(s["deaths"])], 22, UIKit.COLOR_MUTED))
	content.add_child(UIKit.label("セーブデータ（エクスポート / インポート用テキスト）", 22, UIKit.COLOR_TEXT, true))
	var text := TextEdit.new()
	text.custom_minimum_size = Vector2(0, 220)
	text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	text.add_theme_font_size_override("font_size", 14)
	content.add_child(text)
	var row := UIKit.hbox()
	row.add_child(UIKit.button("エクスポート", func() -> void:
		text.text = SaveManager.export_to_string()
		DisplayServer.clipboard_set(text.text)
		_set_status("セーブデータをコピーした"), 200))
	row.add_child(UIKit.button("インポート", func() -> void:
		UIKit.confirm(self, "現在のデータを上書きしてインポートする？", "インポート", func() -> void:
			if SaveManager.import_from_string(text.text):
				(modal["overlay"] as Node).queue_free()
				navigate.emit("exploration" if GameState.run != null else "base")
			else:
				_set_status("インポート失敗: データが不正")), 200))
	content.add_child(row)
	content.add_child(HSeparator.new())
	var reset := UIKit.button("データを初期化", func() -> void:
		UIKit.confirm(self, "すべての建築物と素材を消して最初からやり直す？\nこの操作は取り消せない。", "初期化", func() -> void:
			SaveManager.reset_all()
			(modal["overlay"] as Node).queue_free()
			navigate.emit("base")))
	reset.add_theme_color_override("font_color", UIKit.COLOR_DANGER)
	content.add_child(reset)
