class_name InputActions
extends RefCounted
## キーボード操作のアクションを実行時に登録する（タッチ・マウスでの操作が基本）。

const BINDINGS: Dictionary = {
	"move_up": [KEY_UP, KEY_W],
	"move_down": [KEY_DOWN, KEY_S],
	"move_left": [KEY_LEFT, KEY_A],
	"move_right": [KEY_RIGHT, KEY_D],
	"wait_turn": [KEY_SPACE, KEY_PERIOD],
	"open_inventory": [KEY_I, KEY_TAB],
}


static func ensure() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for keycode: Key in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = keycode
			InputMap.action_add_event(action, ev)
