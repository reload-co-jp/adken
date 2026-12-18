class_name TapInput
extends RefCounted
## タッチとマウスを共通の「タップ」「ポイント」操作に変換する。
## タッチは project 設定 emulate_mouse_from_touch によりマウスイベントとして届くため、
## ここでは InputEventMouseButton / InputEventMouseMotion と、念のため ScreenTouch を扱う。
## ゲームロジックはこのクラスの結果（座標）だけを受け取り、入力デバイスを意識しない。

const DRAG_THRESHOLD := 24.0

var _press_pos: Vector2 = Vector2.ZERO
var _pressed := false
var _dragged := false


## タップが確定したら true。位置は last_position で取得する。
var last_position: Vector2 = Vector2.ZERO


func handle(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return false
		return _press_release(mb.pressed, mb.position)
	if event is InputEventScreenTouch and not _emulating_mouse():
		var st := event as InputEventScreenTouch
		if st.index != 0:
			return false
		return _press_release(st.pressed, st.position)
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		last_position = mm.position
		if _pressed and mm.position.distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragged = true
	return false


## ポインタ移動（マウスホバー・ドラッグ中）の位置が更新されたか。
static func is_pointer_motion(event: InputEvent) -> bool:
	return event is InputEventMouseMotion or event is InputEventScreenDrag


func _press_release(pressed: bool, pos: Vector2) -> bool:
	last_position = pos
	if pressed:
		_pressed = true
		_dragged = false
		_press_pos = pos
		return false
	var was_tap := _pressed and not _dragged
	_pressed = false
	return was_tap


static func _emulating_mouse() -> bool:
	return bool(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true))
