extends Node
## データ駆動コンテンツ（アイテム・資源・敵・街・建築パーツ・バランス値）を読み込む。
## Autoload 名: GameData

const DATA_DIR := "res://data"

var balance: Dictionary = {}
var items: Dictionary = {}          # id -> Dictionary
var tool_recipes: Array[Dictionary] = []
var resource_nodes: Dictionary = {} # id -> Dictionary
var enemies: Dictionary = {}        # id -> Dictionary
var cities: Array[Dictionary] = []
var building_parts: Dictionary = {} # id -> Dictionary
var building_part_order: Array[String] = []


func _init() -> void:
	reload()


func reload() -> void:
	balance = _load_json("balance.json")
	items.clear()
	tool_recipes.clear()
	var item_data: Dictionary = _load_json("items/items.json")
	for entry: Dictionary in item_data.get("items", []):
		items[entry["id"]] = entry
	for entry: Dictionary in item_data.get("tool_recipes", []):
		tool_recipes.append(entry)

	resource_nodes = _index(_load_json("resources/resource_nodes.json").get("nodes", []))
	enemies = _index(_load_json("enemies/enemies.json").get("enemies", []))

	cities.clear()
	for entry: Dictionary in _load_json("cities/cities.json").get("cities", []):
		cities.append(entry)

	building_parts.clear()
	building_part_order.clear()
	for entry: Dictionary in _load_json("buildings/buildings.json").get("parts", []):
		building_parts[entry["id"]] = entry
		building_part_order.append(entry["id"])


func get_balance(key: String, default_value: Variant = null) -> Variant:
	return balance.get(key, default_value)


func get_item(id: String) -> Dictionary:
	return items.get(id, {})


func item_name(id: String) -> String:
	return str(get_item(id).get("name", id))


func is_stackable(id: String) -> bool:
	return str(get_item(id).get("category", "material")) != "tool"


func get_city(id: String) -> Dictionary:
	for city: Dictionary in cities:
		if city["id"] == id:
			return city
	return {}


func get_building_part(id: String) -> Dictionary:
	return building_parts.get(id, {})


func get_tool_recipe(id: String) -> Dictionary:
	for recipe: Dictionary in tool_recipes:
		if recipe["id"] == id:
			return recipe
	return {}


func format_cost(cost: Dictionary) -> String:
	var parts: PackedStringArray = []
	for item_id: String in cost:
		parts.append("%s×%d" % [item_name(item_id), int(cost[item_id])])
	return "、".join(parts)


static func _index(list: Array) -> Dictionary:
	var result: Dictionary = {}
	for entry: Dictionary in list:
		result[entry["id"]] = entry
	return result


static func _load_json(relative_path: String) -> Dictionary:
	var path := "%s/%s" % [DATA_DIR, relative_path]
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("データ読み込み失敗: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		return parsed
	push_error("JSON 形式エラー: %s" % path)
	return {}
