extends Node
## 永続的な進行状態（拠点・保管素材・持ち物・解放状況）と進行中の探索を保持する。
## Autoload 名: GameState

signal changed
signal toast(text: String)

var storage := MaterialStorage.new()
var carry: Inventory
var build: BuildGrid
var unlocked_cities: Array[String] = []
var unlocked_recipes: Array[String] = []
var stats: Dictionary = {"runs": 0, "returns": 0, "deaths": 0}
var run: ExplorationRun = null


func _ready() -> void:
	if carry == null:
		new_game()


func new_game() -> void:
	carry = Inventory.new(int(GameData.get_balance("inventory_slots", 10)), int(GameData.get_balance("max_stack", 99)))
	build = BuildGrid.new(int(GameData.get_balance("base_width", 20)), int(GameData.get_balance("base_height", 20)))
	var start: Dictionary = GameData.get_balance("starting_storage", {})
	storage.load_data(start)
	for tool_id: String in GameData.get_balance("starting_carry", []):
		carry.add(tool_id, 1)
	unlocked_cities.clear()
	for city: Dictionary in GameData.cities:
		if bool(city.get("unlocked_by_default", false)):
			unlocked_cities.append(str(city["id"]))
	unlocked_recipes.clear()
	for recipe: Dictionary in GameData.tool_recipes:
		unlocked_recipes.append(str(recipe["id"]))
	stats = {"runs": 0, "returns": 0, "deaths": 0}
	run = null


func is_city_unlocked(city_id: String) -> bool:
	return city_id in unlocked_cities


# --- 探索 ---------------------------------------------------------------------

func start_run(city_id: String, seed_value: int = -1) -> ExplorationRun:
	if run != null:
		return run
	var city := GameData.get_city(city_id)
	if city.is_empty() or not is_city_unlocked(city_id):
		return null
	run = ExplorationRun.create(city, carry, seed_value)
	stats["runs"] = int(stats["runs"]) + 1
	changed.emit()
	return run


## 帰還成功: 素材・食料を保管領域へ移す。道具は持ち物に残す。
func complete_run() -> Dictionary:
	var brought: Dictionary = {}
	for i in carry.capacity:
		var slot := carry.slots[i]
		if slot.is_empty() or not GameData.is_stackable(slot["id"]):
			continue
		var taken := carry.take_from_slot(i)
		storage.add(taken["id"], int(taken["count"]))
		brought[taken["id"]] = int(brought.get(taken["id"], 0)) + int(taken["count"])
	stats["returns"] = int(stats["returns"]) + 1
	run = null
	changed.emit()
	return brought


## 死亡: 探索中の所持品（道具含む）をすべて失い、探索状態を破棄する。HP は次回探索で全快。
func fail_run() -> void:
	carry.clear()
	stats["deaths"] = int(stats["deaths"]) + 1
	run = null
	changed.emit()


# --- 持ち物と保管領域の移動 ---------------------------------------------------

func carry_out(item_id: String, count: int = 1) -> int:
	var n := mini(count, storage.count_of(item_id))
	n = carry.addable_amount(item_id, n)
	if n <= 0:
		return 0
	storage.remove(item_id, n)
	carry.add(item_id, n)
	changed.emit()
	return n


func put_away(slot_index: int) -> bool:
	var taken := carry.take_from_slot(slot_index)
	if taken.is_empty():
		return false
	storage.add(taken["id"], int(taken["count"]))
	changed.emit()
	return true


# --- 建築 ---------------------------------------------------------------------

func can_place(part_id: String, p: Vector2i) -> String:
	var err := build.validate(part_id, p)
	if err != "":
		return err
	if not storage.has_all(GameData.get_building_part(part_id).get("cost", {})):
		return "素材が足りない"
	return ""


func place_building(part_id: String, p: Vector2i) -> String:
	var err := can_place(part_id, p)
	if err != "":
		return err
	var part := GameData.get_building_part(part_id)
	storage.consume(part.get("cost", {}))
	var replaced := build.place(part_id, p)
	if replaced != "":
		_refund(replaced)
	changed.emit()
	return ""


func remove_building(p: Vector2i) -> String:
	var err := build.validate_remove(p)
	if err != "":
		return err
	var removed := build.remove(p)
	var refunded := _refund(removed)
	toast.emit("%sを撤去%s" % [GameData.get_building_part(removed).get("name", "?"), ("（回収: %s）" % GameData.format_cost(refunded)) if not refunded.is_empty() else ""])
	changed.emit()
	return ""


func _refund(part_id: String) -> Dictionary:
	var rate := float(GameData.get_balance("demolish_refund_rate", 0.5))
	var refunded: Dictionary = {}
	var cost: Dictionary = GameData.get_building_part(part_id).get("cost", {})
	for id: String in cost:
		var n := floori(int(cost[id]) * rate)
		if n > 0:
			storage.add(id, n)
			refunded[id] = n
	return refunded


# --- 製作 ---------------------------------------------------------------------

func can_craft(recipe_id: String) -> String:
	if not build.has_facility("workbench"):
		return "作業台が必要"
	if not recipe_id in unlocked_recipes:
		return "未解放のレシピ"
	var recipe := GameData.get_tool_recipe(recipe_id)
	if recipe.is_empty():
		return "不明なレシピ"
	if not storage.has_all(recipe.get("cost", {})):
		return "素材が足りない"
	return ""


## 製作した道具は保管領域に入る。
func craft(recipe_id: String) -> String:
	var err := can_craft(recipe_id)
	if err != "":
		return err
	var recipe := GameData.get_tool_recipe(recipe_id)
	storage.consume(recipe.get("cost", {}))
	storage.add(str(recipe["result"]), 1)
	changed.emit()
	return ""


# --- セーブ -------------------------------------------------------------------

func base_to_data() -> Dictionary:
	return {
		"storage": storage.to_data(),
		"carry": carry.to_data(),
		"buildings": build.to_data(),
		"unlocked_cities": Array(unlocked_cities),
		"unlocked_recipes": Array(unlocked_recipes),
		"stats": stats.duplicate(),
	}


func load_base_data(data: Dictionary) -> void:
	new_game()
	storage.load_data(data.get("storage", {}))
	carry.load_data(data.get("carry", []))
	build.load_data(data.get("buildings", []))
	unlocked_cities.clear()
	for id: Variant in data.get("unlocked_cities", []):
		unlocked_cities.append(str(id))
	# データ側で初期解放された街は常に解放済みとする
	for city: Dictionary in GameData.cities:
		if bool(city.get("unlocked_by_default", false)) and not is_city_unlocked(str(city["id"])):
			unlocked_cities.append(str(city["id"]))
	unlocked_recipes.clear()
	for id: Variant in data.get("unlocked_recipes", []):
		unlocked_recipes.append(str(id))
	var s: Dictionary = data.get("stats", {})
	for key: String in stats:
		stats[key] = int(s.get(key, 0))
	changed.emit()


func restore_run(data: Dictionary) -> void:
	run = ExplorationRun.from_data(data, carry)
