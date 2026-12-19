class_name EnemyState
extends RefCounted
## 探索中の敵1体の状態。

var type_id: String
var pos: Vector2i
var hp: int
var turn_counter: int = 0


func _init(id: String = "", position: Vector2i = Vector2i.ZERO, hit_points: int = 1) -> void:
	type_id = id
	pos = position
	hp = hit_points


func def() -> Dictionary:
	return GameData.enemies.get(type_id, {})


func display_name() -> String:
	return str(def().get("name", type_id))


func is_alive() -> bool:
	return hp > 0


func to_data() -> Dictionary:
	return {"type": type_id, "x": pos.x, "y": pos.y, "hp": hp, "turn_counter": turn_counter}


static func from_data(data: Dictionary) -> EnemyState:
	var e := EnemyState.new(str(data["type"]), Vector2i(int(data["x"]), int(data["y"])), int(data["hp"]))
	e.turn_counter = int(data.get("turn_counter", 0))
	return e


static func spawn(id: String, position: Vector2i) -> EnemyState:
	var d: Dictionary = GameData.enemies.get(id, {})
	return EnemyState.new(id, position, int(d.get("hp", 1)))
