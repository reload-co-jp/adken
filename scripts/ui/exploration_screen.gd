extends Control
## 探索画面。マップ・HP・ログ・下部操作ボタン・インベントリを表示し、
## 入力を ExplorationRun の行動に変換する。

signal navigate(target: String)

var run: ExplorationRun
var map_view: MapView
var _hp_label: Label
var _info_label: Label
var _log_label: Label
var _return_button: Button
var _log: PackedStringArray = []
var _auto_path: Array[Vector2i] = []
var _auto_timer: Timer
var _result_shown := false


func _ready() -> void:
	run = GameState.run
	if run == null:
		navigate.emit.call_deferred("base")
		return
	_build_ui()
	run.message.connect(_on_message)
	run.state_changed.connect(_on_state_changed)
	run.player_died.connect(_on_player_died)
	run.returned_home.connect(_on_returned)
	_auto_timer = Timer.new()
	_auto_timer.wait_time = float(GameData.get_balance("auto_move_step_seconds", 0.12))
	_auto_timer.timeout.connect(_auto_step)
	add_child(_auto_timer)
	_on_message("%sに到着。改札（出）に戻ると帰還できる" % run.city.get("name", ""))
	_refresh()


func _build_ui() -> void:
	var root := UIKit.vbox(8)
	var wrapper := UIKit.margin(root, 12)
	wrapper.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wrapper)

	var top := UIKit.hbox(16)
	var city_label := UIKit.label(str(run.city.get("name", "")), 30, UIKit.COLOR_ACCENT)
	top.add_child(city_label)
	_hp_label = UIKit.label("", 30, UIKit.COLOR_DANGER)
	top.add_child(_hp_label)
	_info_label = UIKit.label("", 22, UIKit.COLOR_MUTED)
	_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(_info_label)
	root.add_child(top)

	map_view = MapView.new()
	map_view.run = run
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.cell_tapped.connect(_on_cell_tapped)
	root.add_child(map_view)

	_log_label = UIKit.label("", 22, UIKit.COLOR_TEXT, true)
	_log_label.custom_minimum_size = Vector2(0, 90)
	_log_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	root.add_child(_log_label)

	var bottom := UIKit.hbox(10)
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	var inv_btn := UIKit.button("持ち物", _open_inventory, 150)
	var wait_btn := UIKit.button("待機", func() -> void: _act(func() -> bool: return run.wait_turn()), 150)
	_return_button = UIKit.button("帰還", _on_return_pressed, 150)
	for b: Button in [inv_btn, wait_btn, _return_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bottom.add_child(b)
	root.add_child(bottom)


func _unhandled_input(event: InputEvent) -> void:
	if run == null or run.finished or _has_modal():
		return
	var dir := Vector2i.ZERO
	if event.is_action_pressed("move_up"):
		dir = Vector2i.UP
	elif event.is_action_pressed("move_down"):
		dir = Vector2i.DOWN
	elif event.is_action_pressed("move_left"):
		dir = Vector2i.LEFT
	elif event.is_action_pressed("move_right"):
		dir = Vector2i.RIGHT
	elif event.is_action_pressed("wait_turn"):
		_act(func() -> bool: return run.wait_turn())
		get_viewport().set_input_as_handled()
		return
	elif event.is_action_pressed("open_inventory"):
		_open_inventory()
		get_viewport().set_input_as_handled()
		return
	if dir != Vector2i.ZERO:
		_stop_auto()
		_act(func() -> bool: return run.move_dir(dir))
		get_viewport().set_input_as_handled()


# --- 入力 → 行動 ---------------------------------------------------------------

func _on_cell_tapped(cell: Vector2i) -> void:
	if run.finished or _has_modal():
		return
	_stop_auto()
	if cell == run.player_pos:
		if run.is_on_entrance():
			_on_return_pressed()
		return
	if run.is_adjacent(cell):
		_act(func() -> bool: return run.interact(cell))
		return
	var path := run.path_to(cell)
	if path.is_empty():
		_on_message("そこへは行けない（未探索 or 経路なし）")
		return
	_auto_path = path
	map_view.path_preview = path.duplicate()
	_auto_step(true)
	if not _auto_path.is_empty():
		_auto_timer.start()


## 自動移動の1歩。障害物・敵を検出したら停止する。
func _auto_step(first: bool = false) -> void:
	if _auto_path.is_empty() or run.finished:
		_stop_auto()
		return
	var stop_dist := int(GameData.get_balance("auto_move_enemy_stop_distance", 3))
	if not first and run.visible_enemy_within(stop_dist):
		_on_message("敵が近いため停止")
		_stop_auto()
		return
	var next: Vector2i = _auto_path.pop_front()
	if not run.is_adjacent(next) or not run.map.is_free(next) or run.enemy_at(next) != null:
		_on_message("進路がふさがっているため停止")
		_stop_auto()
		return
	var expected := next
	run.move_to(next)
	map_view.path_preview = _auto_path.duplicate()
	if run.player_pos != expected:
		# エスカレーター等で運ばれたら経路を打ち切る
		_stop_auto()
		return
	if first and run.visible_enemy_within(stop_dist):
		_stop_auto()


func _stop_auto() -> void:
	_auto_path.clear()
	if _auto_timer != null:
		_auto_timer.stop()
	if map_view != null:
		map_view.path_preview.clear()
		map_view.queue_redraw()


func _act(action: Callable) -> void:
	if run.finished:
		return
	action.call()


func _on_return_pressed() -> void:
	if run.finished:
		return
	if not run.is_on_entrance():
		_on_message("帰還するには改札（出）まで戻る")
		return
	run.try_return()


# --- 状態更新 -----------------------------------------------------------------

func _on_message(text: String) -> void:
	_log.append(text)
	if _log.size() > 3:
		_log = _log.slice(_log.size() - 3)
	if _log_label != null:
		_log_label.text = "\n".join(_log)


func _on_state_changed() -> void:
	_refresh()
	if not run.finished:
		SaveManager.save_run()


func _refresh() -> void:
	_hp_label.text = "HP " + "♥".repeat(run.hp) + "♡".repeat(maxi(0, run.max_hp - run.hp))
	var used := run.inventory.capacity - run.inventory.free_slot_count()
	_info_label.text = "ターン %d  持ち物 %d/%d  攻撃 %d" % [run.turn, used, run.inventory.capacity, run.attack_power()]
	_return_button.disabled = not run.is_on_entrance()
	map_view.queue_redraw()


func _on_player_died() -> void:
	_stop_auto()
	GameState.fail_run()
	SaveManager.clear_run()
	SaveManager.save_base()
	# 倒れるアニメを見せてから結果を出す
	await get_tree().create_timer(0.9).timeout
	if not is_inside_tree():
		return
	_show_result("力尽きた…", "探索中の所持品をすべて失った。\n拠点の建築物と保管素材は無事。HP は全回復した。", UIKit.COLOR_DANGER)


func _on_returned() -> void:
	_stop_auto()
	var brought := GameState.complete_run()
	SaveManager.clear_run()
	SaveManager.save_base()
	var text := "持ち帰った素材は保管庫へ移した。\n"
	if brought.is_empty():
		text += "（持ち帰った素材なし）"
	else:
		text += GameData.format_cost(brought)
	_show_result("帰還成功", text, UIKit.COLOR_OK)


func _show_result(title: String, body: String, color: Color) -> void:
	if _result_shown:
		return
	_result_shown = true
	_refresh()
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.7)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(600.0, get_viewport_rect().size.x - 32.0), 0)
	center.add_child(panel)
	var box := UIKit.vbox(18)
	panel.add_child(box)
	box.add_child(UIKit.label(title, 40, color))
	box.add_child(UIKit.label(body, 26, UIKit.COLOR_TEXT, true))
	box.add_child(UIKit.button("拠点へ", func() -> void: navigate.emit("base")))
	add_child(overlay)


# --- インベントリ -------------------------------------------------------------

var _inventory_modal: Dictionary = {}


func _has_modal() -> bool:
	return _result_shown or UIKit.has_modal(self)


func _open_inventory() -> void:
	if run.finished:
		return
	_stop_auto()
	_inventory_modal = UIKit.modal(self, "持ち物 (%d/%d)" % [run.inventory.capacity - run.inventory.free_slot_count(), run.inventory.capacity])
	_fill_inventory(_inventory_modal["content"])


func _fill_inventory(content: VBoxContainer) -> void:
	for child in content.get_children():
		child.queue_free()
	content.add_child(UIKit.label("HP %d/%d　攻撃力 %d" % [run.hp, run.max_hp, run.attack_power()], 24, UIKit.COLOR_MUTED))
	for i in run.inventory.capacity:
		var slot := run.inventory.slots[i]
		var row := UIKit.hbox(12)
		if slot.is_empty():
			row.add_child(UIKit.label("（空き）", 24, UIKit.COLOR_MUTED))
			content.add_child(row)
			continue
		var item := GameData.get_item(slot["id"])
		row.add_child(UIKit.item_icon(slot["id"]))
		var name_label := UIKit.label("%s ×%d" % [item.get("name", "?"), int(slot["count"])], 26)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var index := i
		if int(item.get("heal", 0)) > 0:
			row.add_child(UIKit.button("使う", func() -> void: _use_item(index), 110))
		row.add_child(UIKit.button("捨てる", func() -> void: _confirm_discard(index), 110))
		content.add_child(row)


func _use_item(index: int) -> void:
	run.use_item(index)
	_close_inventory()


func _confirm_discard(index: int) -> void:
	var slot := run.inventory.slots[index]
	if slot.is_empty():
		return
	UIKit.confirm(self, "%s×%dを捨てる？\n捨てたアイテムは戻らない。" % [GameData.item_name(slot["id"]), int(slot["count"])], "捨てる", func() -> void:
		run.discard(index)
		if not _inventory_modal.is_empty() and is_instance_valid(_inventory_modal["overlay"]):
			_fill_inventory(_inventory_modal["content"]))


func _close_inventory() -> void:
	if not _inventory_modal.is_empty() and is_instance_valid(_inventory_modal["overlay"]):
		(_inventory_modal["overlay"] as Node).queue_free()
	_inventory_modal = {}
