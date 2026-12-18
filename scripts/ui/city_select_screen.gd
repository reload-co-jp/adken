extends Control
## 街選択画面。解放済みの街のみ出発できる。

signal navigate(target: String)


func _ready() -> void:
	var root := UIKit.vbox(14)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	var wrapper := UIKit.margin(root, 20)
	wrapper.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(wrapper)

	var header := UIKit.hbox()
	var title := UIKit.label("探索する街を選ぶ", 36, UIKit.COLOR_ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(UIKit.button("拠点へ戻る", func() -> void: navigate.emit("base"), 200))
	root.add_child(header)

	var carry_text := _carry_summary()
	root.add_child(UIKit.label("持ち物: " + carry_text, 22, UIKit.COLOR_MUTED, true))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var list := UIKit.vbox(14)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for city: Dictionary in GameData.cities:
		list.add_child(_city_card(city))


func _city_card(city: Dictionary) -> Control:
	var unlocked := GameState.is_city_unlocked(str(city["id"]))
	var playable := unlocked and city.has("generator")
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not playable:
		panel.modulate = Color(1, 1, 1, 0.55)
	var box := UIKit.vbox(6)
	panel.add_child(box)
	var head := UIKit.hbox()
	var name_label := UIKit.label(str(city["name"]), 34)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var stars := "★".repeat(int(city.get("difficulty", 1))) + "☆".repeat(maxi(0, 5 - int(city.get("difficulty", 1))))
	head.add_child(UIKit.label("難易度 " + stars, 22, Color("#ffd060")))
	box.add_child(head)
	box.add_child(UIKit.label(str(city.get("description", "")), 22, UIKit.COLOR_MUTED, true))
	var res: Array = city.get("main_resources", [])
	box.add_child(UIKit.label("主な資源: " + "、".join(PackedStringArray(res)), 22, UIKit.COLOR_TEXT, true))
	var go := UIKit.button("出発" if playable else "未解放", func() -> void: _depart(str(city["id"])), 220)
	go.disabled = not playable
	var row := UIKit.hbox()
	row.add_child(UIKit.spacer())
	row.add_child(go)
	box.add_child(row)
	return panel


func _carry_summary() -> String:
	var totals := GameState.carry.totals()
	if totals.is_empty():
		return "なし（素手で探索）"
	var parts: PackedStringArray = []
	for id: String in totals:
		parts.append("%s×%d" % [GameData.item_name(id), int(totals[id])])
	return "、".join(parts)


func _depart(city_id: String) -> void:
	if GameState.start_run(city_id) != null:
		SaveManager.save_all()
		navigate.emit("exploration")
