extends Control
## ルート。画面（拠点・街選択・探索）を切り替える。

const SCREENS: Dictionary = {
	"base": preload("res://scenes/base/base_screen.tscn"),
	"city_select": preload("res://scenes/city_select/city_select_screen.tscn"),
	"exploration": preload("res://scenes/exploration/exploration_screen.tscn"),
}

var _current: Control = null


func _ready() -> void:
	InputActions.ensure()
	theme = UIKit.make_theme()
	add_child(UIKit.background())
	# 探索中に中断していた場合は探索を再開する
	if GameState.run != null:
		navigate("exploration")
	else:
		navigate("base")


func navigate(target: String) -> void:
	if _current != null:
		_current.queue_free()
		_current = null
	var scene: PackedScene = SCREENS.get(target, SCREENS["base"])
	_current = scene.instantiate()
	_current.connect("navigate", navigate)
	add_child(_current)
