class_name ExplorationRun
extends RefCounted
## 1回の探索の状態とターン処理（表示から独立したゲームロジック）。
## ターン: プレイヤー行動 → 敵行動 → 状態更新 → ターン終了。

signal message(text: String)
signal state_changed
signal player_died
signal returned_home
## 表示用の通知。kind は "attack" / "gather"、target は対象マス。
signal player_acted(kind: String, target: Vector2i)
signal player_damaged(amount: int)

var city_id: String
var city: Dictionary
var map: DungeonMap
var enemies: Array[EnemyState] = []
var inventory: Inventory
var player_pos: Vector2i
var hp: int
var max_hp: int
var turn: int = 0
var finished: bool = false
var rng := RandomNumberGenerator.new()


static func create(city_data: Dictionary, carry: Inventory, seed_value: int = -1) -> ExplorationRun:
	var run := ExplorationRun.new()
	run.city_id = str(city_data["id"])
	run.city = city_data
	run.inventory = carry
	if seed_value < 0:
		run.rng.randomize()
	else:
		run.rng.seed = seed_value
	var gen := MapGenerator.generate(city_data, run.rng)
	run.map = gen.map
	run.enemies = gen.enemies
	run.player_pos = gen.map.entrance
	run.max_hp = int(GameData.get_balance("player_max_hp", 5))
	run.hp = run.max_hp
	run._update_visibility()
	return run


# --- 参照系 -------------------------------------------------------------------

func enemy_at(p: Vector2i) -> EnemyState:
	for e in enemies:
		if e.is_alive() and e.pos == p:
			return e
	return null


func is_visible(p: Vector2i) -> bool:
	return _visible.has(p)


func is_on_entrance() -> bool:
	return player_pos == map.entrance


func is_adjacent(p: Vector2i) -> bool:
	return absi(p.x - player_pos.x) + absi(p.y - player_pos.y) == 1


## プレイヤーから一定距離以内に見えている敵がいるか（自動移動の停止判定）。
func visible_enemy_within(distance: int) -> bool:
	for e in enemies:
		if not e.is_alive() or not is_visible(e.pos):
			continue
		if absi(e.pos.x - player_pos.x) + absi(e.pos.y - player_pos.y) <= distance:
			return true
	return false


## 探索済みの通行可能マスを辿る経路。goal が設置物や敵なら隣接マスまでの経路。
func path_to(goal: Vector2i) -> Array[Vector2i]:
	var passable := func(p: Vector2i) -> bool:
		return map.is_explored(p) and map.is_free(p) and enemy_at(p) == null
	if not map.in_bounds(goal) or not map.is_explored(goal):
		return []
	if passable.call(goal):
		return map.find_path(player_pos, goal, passable)
	# 設置物・敵: 隣接マスで最も近い場所まで
	var best: Array[Vector2i] = []
	for d in DungeonMap.DIRS:
		var n := goal + d
		if n == player_pos:
			return []
		if not passable.call(n):
			continue
		var p := map.find_path(player_pos, n, passable)
		if not p.is_empty() and (best.is_empty() or p.size() < best.size()):
			best = p
	return best


func attack_power() -> int:
	return inventory.best_attack(int(GameData.get_balance("bare_hand_attack", 1)))


# --- プレイヤー行動（成功時のみターン消費） ---------------------------------

## マス p に対する標準操作。隣接なら攻撃・採集・移動を自動判定。
func interact(p: Vector2i) -> bool:
	if finished or not is_adjacent(p):
		return false
	var enemy := enemy_at(p)
	if enemy != null:
		return attack(enemy)
	if map.objects.has(p):
		return gather(p)
	return move_to(p)


func move_dir(dir: Vector2i) -> bool:
	return interact(player_pos + dir)


func move_to(p: Vector2i) -> bool:
	if finished or not is_adjacent(p) or not map.is_free(p) or enemy_at(p) != null:
		return false
	player_pos = p
	_apply_conveyor()
	_end_turn()
	return true


func gather(p: Vector2i) -> bool:
	if finished or not is_adjacent(p) or not map.objects.has(p):
		return false
	var node: Dictionary = GameData.resource_nodes.get(map.objects[p], {})
	var tool := str(node.get("tool", ""))
	if tool != "" and not inventory.has_tool(tool):
		message.emit("%sの採集には%sが必要" % [node.get("name", "?"), _tool_label(tool)])
		return false
	var drops := _roll_drops(node.get("drops", []))
	var any_space := false
	for item_id: String in drops:
		if inventory.addable_amount(item_id, int(drops[item_id])) > 0:
			any_space = true
	if not any_space and not drops.is_empty():
		message.emit("インベントリがいっぱいで採集できない")
		return false
	var got: PackedStringArray = []
	for item_id: String in drops:
		var added := inventory.add(item_id, int(drops[item_id]))
		if added > 0:
			got.append("%s×%d" % [GameData.item_name(item_id), added])
		if added < int(drops[item_id]):
			message.emit("%sが持ちきれなかった" % GameData.item_name(item_id))
	map.objects.erase(p)
	player_acted.emit("gather", p)
	message.emit("%sを採集: %s" % [node.get("name", "?"), "、".join(got) if not got.is_empty() else "何も得られなかった"])
	_end_turn()
	return true


func attack(enemy: EnemyState) -> bool:
	if finished or enemy == null or not enemy.is_alive() or not is_adjacent(enemy.pos):
		return false
	var dmg := attack_power()
	enemy.hp -= dmg
	player_acted.emit("attack", enemy.pos)
	if enemy.is_alive():
		message.emit("%sに%dダメージ" % [enemy.display_name(), dmg])
	else:
		message.emit("%sを倒した" % enemy.display_name())
		_give_enemy_drops(enemy)
		enemies.erase(enemy)
	_end_turn()
	return true


func use_item(slot_index: int) -> bool:
	if finished or slot_index < 0 or slot_index >= inventory.capacity:
		return false
	var slot := inventory.slots[slot_index]
	if slot.is_empty():
		return false
	var item := GameData.get_item(slot["id"])
	var heal := int(item.get("heal", 0))
	if heal <= 0:
		message.emit("%sは使用できない" % item.get("name", "?"))
		return false
	if hp >= max_hp:
		message.emit("HPは満タン")
		return false
	inventory.take_from_slot(slot_index, 1)
	var before := hp
	hp = mini(max_hp, hp + heal)
	message.emit("%sを使用: HP+%d" % [item.get("name", "?"), hp - before])
	_end_turn()
	return true


## アイテム破棄（ターン消費なし）。
func discard(slot_index: int) -> bool:
	if finished:
		return false
	var removed := inventory.take_from_slot(slot_index)
	if removed.is_empty():
		return false
	message.emit("%s×%dを捨てた" % [GameData.item_name(removed["id"]), removed["count"]])
	state_changed.emit()
	return true


## 足踏み（1ターン待機）。
func wait_turn() -> bool:
	if finished:
		return false
	_end_turn()
	return true


func try_return() -> bool:
	if finished or not is_on_entrance():
		return false
	finished = true
	message.emit("帰還成功")
	returned_home.emit()
	return true


# --- 内部処理 -----------------------------------------------------------------

var _visible: Dictionary = {}


func _end_turn() -> void:
	turn += 1
	_enemy_phase()
	_update_visibility()
	if hp <= 0 and not finished:
		finished = true
		message.emit("力尽きた…")
		player_died.emit()
	state_changed.emit()


func _enemy_phase() -> void:
	for e in enemies.duplicate():
		if hp <= 0:
			break
		var occupied := func(p: Vector2i) -> bool:
			var other := enemy_at(p)
			return other != null and other != e
		var decision := EnemyAI.decide(e, player_pos, map, occupied)
		match decision.action:
			EnemyAI.Action.MOVE:
				e.pos = decision.target
			EnemyAI.Action.ATTACK:
				var atk := int(e.def().get("attack", 1))
				hp = maxi(0, hp - atk)
				player_damaged.emit(atk)
				message.emit("%sの攻撃: %dダメージ" % [e.display_name(), atk])


func _apply_conveyor() -> void:
	if not map.conveyors.has(player_pos):
		return
	var dir: Vector2i = map.conveyors[player_pos]
	var target := player_pos + dir
	if map.is_free(target) and enemy_at(target) == null:
		player_pos = target
		message.emit("%sで運ばれた" % str(map.tile_defs.get("escalator", {}).get("name", "動く床")))


func _update_visibility() -> void:
	_visible.clear()
	for p in map.visible_cells(player_pos, int(GameData.get_balance("vision_radius", 3))):
		_visible[p] = true
		map.mark_explored(p)


func _roll_drops(drop_list: Array) -> Dictionary:
	var result: Dictionary = {}
	for drop: Dictionary in drop_list:
		if rng.randf() > float(drop.get("chance", 1.0)):
			continue
		var n := rng.randi_range(int(drop.get("min", 1)), int(drop.get("max", 1)))
		if n > 0:
			result[drop["item"]] = int(result.get(drop["item"], 0)) + n
	return result


func _give_enemy_drops(enemy: EnemyState) -> void:
	var drops := _roll_drops(enemy.def().get("drops", []))
	for item_id: String in drops:
		var added := inventory.add(item_id, int(drops[item_id]))
		if added > 0:
			message.emit("%s×%dを入手" % [GameData.item_name(item_id), added])
		if added < int(drops[item_id]):
			message.emit("%sが持ちきれなかった" % GameData.item_name(item_id))


static func _tool_label(tool_type: String) -> String:
	for id: String in GameData.items:
		if str(GameData.items[id].get("tool_type", "")) == tool_type:
			return str(GameData.items[id]["name"])
	return tool_type


# --- セーブ -------------------------------------------------------------------

func to_data() -> Dictionary:
	var enemy_list: Array = []
	for e in enemies:
		enemy_list.append(e.to_data())
	return {
		"city_id": city_id,
		"map": map.to_data(),
		"enemies": enemy_list,
		"player": [player_pos.x, player_pos.y],
		"hp": hp,
		"turn": turn,
		# 64bit 整数は JSON の数値で精度が落ちるため文字列で保存する
		"rng_seed": str(rng.seed),
		"rng_state": str(rng.state),
	}


static func from_data(data: Dictionary, carry: Inventory) -> ExplorationRun:
	var city_data := GameData.get_city(str(data.get("city_id", "")))
	if city_data.is_empty():
		return null
	var run := ExplorationRun.new()
	run.city_id = str(city_data["id"])
	run.city = city_data
	run.inventory = carry
	run.map = DungeonMap.from_data(data["map"], city_data.get("tiles", {}))
	for e: Dictionary in data.get("enemies", []):
		run.enemies.append(EnemyState.from_data(e))
	var p: Array = data.get("player", [0, 0])
	run.player_pos = Vector2i(int(p[0]), int(p[1]))
	run.max_hp = int(GameData.get_balance("player_max_hp", 5))
	run.hp = clampi(int(data.get("hp", run.max_hp)), 1, run.max_hp)
	run.turn = int(data.get("turn", 0))
	run.rng.seed = str(data.get("rng_seed", "0")).to_int()
	run.rng.state = str(data.get("rng_state", "0")).to_int()
	run._update_visibility()
	return run
