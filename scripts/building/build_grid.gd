class_name BuildGrid
extends RefCounted
## 拠点の建築グリッド。レイヤーごとに建築パーツを保持し、配置ルールを検証する。
## 構造力学・崩落判定は持たない。

const LAYERS: Array[String] = ["floor", "wall", "object", "roof"]
## 撤去時に上から順に対象とするレイヤー
const REMOVE_ORDER: Array[String] = ["roof", "object", "wall", "floor"]

var width: int
var height: int
var layers: Dictionary = {}  # layer -> { Vector2i: part_id }


func _init(w: int = 20, h: int = 20) -> void:
	width = w
	height = h
	for layer in LAYERS:
		layers[layer] = {}


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < width and p.y < height


func get_part(layer: String, p: Vector2i) -> String:
	return str(layers[layer].get(p, ""))


func has_floor(p: Vector2i) -> bool:
	return layers["floor"].has(p)


## 床の境界（4近傍のいずれかに床がない）にある床マスか。
func is_floor_boundary(p: Vector2i) -> bool:
	if not has_floor(p):
		return false
	for d in DungeonMap.DIRS:
		if not has_floor(p + d):
			return true
	return false


## 配置可否を検証する。可能なら空文字、不可なら理由を返す。
func validate(part_id: String, p: Vector2i) -> String:
	var part := GameData.get_building_part(part_id)
	if part.is_empty():
		return "不明なパーツ"
	if not in_bounds(p):
		return "範囲外"
	var layer := str(part["layer"])
	var occupied: Dictionary = layers[layer]
	var replaces := str(part.get("replaces", ""))
	if occupied.has(p) and occupied[p] != replaces:
		return "同じ場所に設置済み"
	match str(part.get("rule", "")):
		"empty_ground":
			pass
		"floor_boundary":
			if not has_floor(p):
				return "壁は床の上に設置する"
			if not is_floor_boundary(p):
				return "壁は床の境界に設置する"
			if layers["object"].has(p):
				return "家具・設備がある"
		"on_wall":
			if get_part("wall", p) != replaces:
				return "ドアは壁の位置に設置する"
		"on_floor":
			if not has_floor(p):
				return "床の上に設置する"
		"on_floor_inside":
			if not has_floor(p):
				return "床の上に設置する"
			if layers["wall"].has(p):
				return "壁・ドアの上には置けない"
	if replaces == "" and occupied.has(p):
		return "同じ場所に設置済み"
	return ""


## 検証済みの前提で配置する。置き換えたパーツ ID（なければ空文字）を返す。
func place(part_id: String, p: Vector2i) -> String:
	var layer := str(GameData.get_building_part(part_id)["layer"])
	var previous := get_part(layer, p)
	layers[layer][p] = part_id
	return previous


## 撤去対象（最上位レイヤーのパーツ）。{"layer", "part"} または空。
func removable_at(p: Vector2i) -> Dictionary:
	for layer in REMOVE_ORDER:
		if layers[layer].has(p):
			return {"layer": layer, "part": layers[layer][p]}
	return {}


## 撤去可否。床の上に他のパーツが残っている場合は不可。
func validate_remove(p: Vector2i) -> String:
	var target := removable_at(p)
	if target.is_empty():
		return "撤去するものがない"
	return ""


func remove(p: Vector2i) -> String:
	var target := removable_at(p)
	if target.is_empty():
		return ""
	layers[target["layer"]].erase(p)
	return str(target["part"])


func count_part(part_id: String) -> int:
	var n := 0
	for layer in LAYERS:
		for p: Vector2i in layers[layer]:
			if layers[layer][p] == part_id:
				n += 1
	return n


func has_facility(facility: String) -> bool:
	for p: Vector2i in layers["object"]:
		if str(GameData.get_building_part(layers["object"][p]).get("facility", "")) == facility:
			return true
	return false


func to_data() -> Array:
	var result: Array = []
	for layer in LAYERS:
		for p: Vector2i in layers[layer]:
			result.append([p.x, p.y, layers[layer][p]])
	return result


func load_data(data: Array) -> void:
	for layer in LAYERS:
		layers[layer] = {}
	for entry: Array in data:
		var part_id := str(entry[2])
		var part := GameData.get_building_part(part_id)
		if part.is_empty():
			continue
		var p := Vector2i(int(entry[0]), int(entry[1]))
		if in_bounds(p):
			layers[str(part["layer"])][p] = part_id
