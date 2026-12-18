class_name UIKit
extends RefCounted
## 画面共通の UI 部品生成ヘルパー。タップしやすい大きさを基本とする。

const FONT_PATH := "res://assets/fonts/MPLUS1p-Regular-subset.ttf"
const MIN_TAP := 72.0
const COLOR_BG := Color("#151824")
const COLOR_PANEL := Color("#232838")
const COLOR_ACCENT := Color("#35e0ff")
const COLOR_TEXT := Color("#f0f0f0")
const COLOR_MUTED := Color("#9aa0b4")
const COLOR_DANGER := Color("#ff5a5a")
const COLOR_OK := Color("#5ae08a")

const MODAL_META := &"ui_modal"

static var _font: Font = null


static func font() -> Font:
	if _font == null:
		if ResourceLoader.exists(FONT_PATH):
			_font = load(FONT_PATH)
		else:
			_font = ThemeDB.fallback_font
	return _font


static func make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = font()
	theme.default_font_size = 26
	theme.set_stylebox("normal", "Button", _box(Color("#2f3650"), 10))
	theme.set_stylebox("hover", "Button", _box(Color("#3b4466"), 10))
	theme.set_stylebox("pressed", "Button", _box(Color("#1f8aa0"), 10))
	theme.set_stylebox("disabled", "Button", _box(Color("#252a38"), 10))
	theme.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	theme.set_color("font_disabled_color", "Button", Color("#5c6278"))
	theme.set_stylebox("panel", "PanelContainer", _box(COLOR_PANEL, 14))
	theme.set_stylebox("panel", "Panel", _box(COLOR_PANEL, 14))
	theme.set_constant("separation", "VBoxContainer", 10)
	theme.set_constant("separation", "HBoxContainer", 10)
	return theme


static func _box(color: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


static func button(text: String, on_pressed: Callable, min_width: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(maxf(min_width, MIN_TAP), MIN_TAP)
	b.focus_mode = Control.FOCUS_NONE
	if on_pressed.is_valid():
		b.pressed.connect(on_pressed)
	return b


## wrap=true は幅いっぱいに広がる場所（VBox 直下など）でのみ使う。
## HBox 内で折り返すと最小幅に縮んで縦書きのようになるため既定はオフ。
static func label(text: String, size: int = 26, color: Color = COLOR_TEXT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func vbox(sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep: int = 10) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func margin(child: Control, px: int = 16) -> MarginContainer:
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, px)
	m.add_child(child)
	return m


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func background(color: Color = COLOR_BG) -> ColorRect:
	var bg := ColorRect.new()
	bg.color = color
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bg


## 画面全体を覆うモーダルパネル。戻り値の content にパーツを追加する。
## 背景タップでは閉じない（誤操作防止）。
static func modal(parent: Control, title: String) -> Dictionary:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_meta(MODAL_META, true)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	var vp_size := parent.get_viewport_rect().size
	panel.custom_minimum_size = Vector2(minf(680.0, vp_size.x - 32.0), 0)
	center.add_child(panel)
	var box := vbox(12)
	panel.add_child(box)
	var header := hbox()
	var title_label := label(title, 32, COLOR_ACCENT)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	header.add_child(button("閉じる", overlay.queue_free, 120))
	box.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, minf(820.0, vp_size.y - 260.0))
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var content := vbox(10)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	parent.add_child(overlay)
	return {"overlay": overlay, "content": content, "box": box}


## parent 直下にモーダルが開いているか。
static func has_modal(parent: Node) -> bool:
	for child in parent.get_children():
		if child.has_meta(MODAL_META) and not child.is_queued_for_deletion():
			return true
	return false


## 確認ダイアログ。OK 時に on_ok を呼ぶ。
static func confirm(parent: Control, text: String, ok_text: String, on_ok: Callable) -> void:
	var overlay := Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_meta(MODAL_META, true)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(560.0, parent.get_viewport_rect().size.x - 32.0), 0)
	center.add_child(panel)
	var box := vbox(16)
	panel.add_child(box)
	box.add_child(label(text, 28, COLOR_TEXT, true))
	var row := hbox(16)
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_child(button("キャンセル", overlay.queue_free, 180))
	var ok := button(ok_text, func() -> void:
		overlay.queue_free()
		on_ok.call(), 180)
	ok.add_theme_color_override("font_color", COLOR_DANGER)
	row.add_child(ok)
	box.add_child(row)
	parent.add_child(overlay)


## アイテム表示用の小さな色付きアイコン（色 + 1文字）。
static func item_icon(item_id: String, size: float = 48.0) -> Control:
	var item := GameData.get_item(item_id)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(str(item.get("color", "#888888")))
	sb.set_corner_radius_all(8)
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(size, size)
	var l := Label.new()
	l.text = str(item.get("glyph", "?"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", int(size * 0.55))
	l.add_theme_color_override("font_color", Color.BLACK)
	panel.add_child(l)
	return panel
