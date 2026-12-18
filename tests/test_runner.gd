extends Node
## ヘッドレス実行用のロジックテスト。
## 実行: godot --headless --path . res://tests/test_runner.tscn
## 失敗があれば終了コード 1。

class MemoryStorage extends SaveStorage:
	var files: Dictionary = {}

	func read_text(key: String) -> String:
		return str(files.get(key, ""))

	func write_text(key: String, text: String) -> bool:
		files[key] = text
		return true

	func remove(key: String) -> void:
		files.erase(key)

	func exists(key: String) -> bool:
		return files.has(key)


var _failures: int = 0
var _checks: int = 0
var _current: String = ""


func _ready() -> void:
	SaveManager.storage = MemoryStorage.new()
	for method in get_method_list():
		var name: String = method["name"]
		if name.begins_with("test_"):
			_current = name
			GameState.new_game()
			call(name)
	print("\n%d checks, %d failures" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)


func check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		printerr("FAIL [%s] %s" % [_current, msg])


# --- インベントリ -------------------------------------------------------------

func test_inventory_stacking() -> void:
	var inv := Inventory.new(3, 5)
	check(inv.add("wood", 7) == 7, "スタック上限を超えると次のスロットへ")
	check(inv.free_slot_count() == 1, "2スロット使用")
	check(inv.add("axe", 1) == 1, "道具を追加")
	check(inv.add("pickaxe", 1) == 0, "満杯なら追加できない")
	check(inv.add("wood", 3) == 3, "既存スタックの空きには追加できる")
	check(inv.count_of("wood") == 10, "木材10")
	check(inv.remove("wood", 6), "削除")
	check(inv.count_of("wood") == 4, "木材4")
	check(inv.has_tool("axe"), "斧所持")
	check(not inv.has_tool("pickaxe"), "つるはし未所持")


func test_inventory_tools_do_not_stack() -> void:
	var inv := Inventory.new(10)
	inv.add("axe", 2)
	check(inv.free_slot_count() == 8, "道具は1スロット1個")


func test_inventory_serialization() -> void:
	var inv := Inventory.new(10)
	inv.add("wood", 3)
	inv.add("weapon", 1)
	var inv2 := Inventory.new(10)
	inv2.load_data(JSON.parse_string(JSON.stringify(inv.to_data())))
	check(inv2.count_of("wood") == 3 and inv2.count_of("weapon") == 1, "JSON 往復で同じ内容")
	check(inv2.best_attack(1) == 2, "武器の攻撃力")


# --- マップ生成 ---------------------------------------------------------------

func test_map_generation_connected() -> void:
	var city := GameData.get_city("akihabara")
	for seed_value in range(1, 40):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var gen := MapGenerator.generate(city, rng)
		var m := gen.map
		check(m.width == 15 and m.height == 15, "15×15")
		check(m.get_tile(m.entrance) == "entrance", "入口タイル")
		var reach := m.bfs_distances(m.entrance, m.is_free)
		var free_total := 0
		for y in m.height:
			for x in m.width:
				if m.is_free(Vector2i(x, y)):
					free_total += 1
		check(reach.size() == free_total, "seed %d: 全通行マスが入口から到達可能" % seed_value)
		check(m.objects.size() >= 5, "seed %d: 資源が配置される (%d)" % [seed_value, m.objects.size()])
		check(gen.enemies.size() >= 1, "seed %d: 敵が配置される" % seed_value)
		for e in gen.enemies:
			check(m.is_free(e.pos), "敵は空きマスに配置")
		# 外周は壁
		for x in m.width:
			check(not m.is_terrain_passable(Vector2i(x, 0)), "外周は壁")


func test_map_generation_deterministic() -> void:
	var city := GameData.get_city("akihabara")
	var a := RandomNumberGenerator.new()
	a.seed = 42
	var b := RandomNumberGenerator.new()
	b.seed = 42
	check(MapGenerator.generate(city, a).map.tiles == MapGenerator.generate(city, b).map.tiles, "同じシードで同じマップ")


# --- 探索・戦闘・採集 ---------------------------------------------------------

func _simple_run() -> ExplorationRun:
	## 空の 7×7 マップを手動で作る
	var city := GameData.get_city("akihabara")
	var run := ExplorationRun.new()
	run.city_id = "akihabara"
	run.city = city
	run.inventory = GameState.carry
	run.map = DungeonMap.new(7, 7, city["tiles"])
	for y in range(1, 6):
		for x in range(1, 6):
			run.map.set_tile(Vector2i(x, y), "street")
	run.map.entrance = Vector2i(1, 1)
	run.map.set_tile(run.map.entrance, "entrance")
	run.player_pos = run.map.entrance
	run.max_hp = 5
	run.hp = 5
	run.rng.seed = 1
	return run


func test_move_and_walls() -> void:
	var run := _simple_run()
	check(not run.move_dir(Vector2i.UP), "壁には移動できない")
	check(run.turn == 0, "移動失敗はターンを消費しない")
	check(run.move_dir(Vector2i.RIGHT), "右へ移動")
	check(run.turn == 1 and run.player_pos == Vector2i(2, 1), "ターン消費")
	check(not run.interact(Vector2i(4, 4)), "斜め・遠距離は不可")


func test_gather_requires_tool() -> void:
	var run := _simple_run()
	run.inventory.clear()
	run.map.objects[Vector2i(2, 1)] = "rock"
	check(not run.interact(Vector2i(2, 1)), "つるはしなしで岩は採集不可")
	check(run.turn == 0, "失敗はターン消費なし")
	run.inventory.add("pickaxe", 1)
	check(run.interact(Vector2i(2, 1)), "つるはしで採集")
	check(run.inventory.count_of("stone") >= 2, "石を入手")
	check(not run.map.objects.has(Vector2i(2, 1)), "採集後は消去")
	run.map.objects[Vector2i(1, 2)] = "bush"
	check(run.interact(Vector2i(1, 2)), "草は素手で採集")


func test_gather_full_inventory() -> void:
	var run := _simple_run()
	run.inventory.clear()
	for i in run.inventory.capacity:
		run.inventory.add("axe", 1)
	run.map.objects[Vector2i(2, 1)] = "bush"
	check(not run.interact(Vector2i(2, 1)), "満杯なら採集不可")
	check(run.map.objects.has(Vector2i(2, 1)), "対象は残る")


func test_combat_and_death() -> void:
	var run := _simple_run()
	run.inventory.clear()
	var enemy := EnemyState.spawn("rogue_robot_cleaner", Vector2i(2, 1))
	run.enemies.append(enemy)
	check(run.interact(Vector2i(2, 1)), "隣接する敵を攻撃")
	check(enemy.hp == 2, "素手で1ダメージ")
	check(run.hp == 4, "追跡型は隣接で反撃")
	run.inventory.add("weapon", 1)
	run.interact(Vector2i(2, 1))
	check(not enemy.is_alive() and run.enemies.is_empty(), "武器で撃破")
	var died := [false]
	run.player_died.connect(func() -> void: died[0] = true)
	run.enemies.append(EnemyState.spawn("vending_golem", Vector2i(1, 2)))
	run.hp = 1
	run.wait_turn()
	run.wait_turn()
	check(died[0] and run.finished, "HP0で死亡")


func test_enemy_behaviors() -> void:
	var run := _simple_run()
	run.player_pos = Vector2i(3, 3)
	var chaser := EnemyState.spawn("rogue_robot_cleaner", Vector2i(5, 3))
	var fleer := EnemyState.spawn("gacha_capsule", Vector2i(3, 4))
	run.enemies.append(chaser)
	run.enemies.append(fleer)
	run.wait_turn()
	check(chaser.pos == Vector2i(4, 3), "追跡型は近づく")
	check(absi(fleer.pos.x - 3) + absi(fleer.pos.y - 3) == 2, "小型は離れる")
	var golem := EnemyState.spawn("vending_golem", Vector2i(1, 5))
	run.enemies = [golem]
	var start := golem.pos
	run.wait_turn()
	check(golem.pos == start, "大型は1ターン目は動かない")
	run.wait_turn()
	check(golem.pos != start, "大型は2ターン目に動く")


func test_food_heals() -> void:
	var run := _simple_run()
	run.inventory.clear()
	run.inventory.add("food", 2)
	run.hp = 2
	check(run.use_item(0), "食料使用")
	check(run.hp == 4 and run.turn == 1, "HP回復とターン消費")
	run.hp = 5
	check(not run.use_item(0), "満タンでは使えない")
	run.hp = 4
	run.use_item(0)
	check(run.hp == 5, "最大HPを超えない")


func test_conveyor() -> void:
	var run := _simple_run()
	run.map.set_tile(Vector2i(2, 1), "escalator")
	run.map.conveyors[Vector2i(2, 1)] = Vector2i.DOWN
	run.move_dir(Vector2i.RIGHT)
	check(run.player_pos == Vector2i(2, 2), "エスカレーターで運ばれる")


func test_auto_path_and_fog() -> void:
	var run := _simple_run()
	run._update_visibility()
	check(run.map.is_explored(Vector2i(3, 1)), "視界内は探索済み")
	check(not run.map.is_explored(Vector2i(5, 5)), "遠くは未探索")
	check(run.path_to(Vector2i(5, 5)).is_empty(), "未探索へは自動移動しない")
	check(run.path_to(Vector2i(3, 2)).size() == 3, "最短経路")


# --- 帰還・死亡と拠点 ---------------------------------------------------------

func test_return_and_death_flow() -> void:
	GameState.carry.clear()
	GameState.carry.add("axe", 1)
	var run := GameState.start_run("akihabara", 7)
	check(run != null and run.is_on_entrance(), "入口から開始")
	run.inventory.add("wood", 4)
	run.inventory.add("electronic_parts", 2)
	var before := GameState.storage.count_of("wood")
	check(run.try_return(), "入口で帰還")
	var brought := GameState.complete_run()
	check(GameState.storage.count_of("wood") == before + 4, "素材を保管庫へ")
	check(int(brought.get("electronic_parts", 0)) == 2, "街固有素材も持ち帰り")
	check(GameState.carry.count_of("axe") == 1, "道具は持ち物に残る")
	check(GameState.run == null, "探索状態は破棄")

	GameState.build.place("floor", Vector2i(0, 0))
	var run2 := GameState.start_run("akihabara", 8)
	run2.inventory.add("iron", 3)
	var stored_wood := GameState.storage.count_of("wood")
	GameState.fail_run()
	check(GameState.carry.is_empty(), "死亡で所持品（道具含む）を全ロスト")
	check(GameState.storage.count_of("wood") == stored_wood, "保管素材は維持")
	check(GameState.build.has_floor(Vector2i(0, 0)), "建築物は維持")


func test_locked_city() -> void:
	check(GameState.start_run("shinjuku") == null, "未解放の街には出発できない")


# --- 建築 ---------------------------------------------------------------------

func test_building_rules() -> void:
	GameState.storage.load_data({"wood": 100, "stone": 10})
	check(GameState.place_building("wall", Vector2i(3, 3)) != "", "床なしで壁は不可")
	check(GameState.place_building("furniture", Vector2i(3, 3)) != "", "床なしで家具は不可")
	for y in range(2, 6):
		for x in range(2, 6):
			check(GameState.place_building("floor", Vector2i(x, y)) == "", "床設置")
	check(GameState.place_building("floor", Vector2i(2, 2)) != "", "同座標同レイヤーは重複不可")
	check(GameState.place_building("wall", Vector2i(3, 3)) != "", "内側には壁を置けない")
	check(GameState.place_building("wall", Vector2i(2, 3)) == "", "境界に壁")
	check(GameState.place_building("door", Vector2i(2, 4)) != "", "壁のない場所にドアは不可")
	check(GameState.place_building("door", Vector2i(2, 3)) == "", "壁の位置にドア")
	check(GameState.build.get_part("wall", Vector2i(2, 3)) == "door", "ドアが壁を置き換え")
	check(GameState.place_building("furniture", Vector2i(2, 3)) != "", "ドア上に家具不可")
	check(GameState.place_building("workbench", Vector2i(3, 3)) == "", "作業台")
	check(GameState.place_building("furniture", Vector2i(3, 3)) != "", "同じマスに家具重複不可")
	check(GameState.place_building("roof", Vector2i(3, 3)) == "", "屋根は床の上")
	check(GameState.place_building("roof", Vector2i(10, 10)) != "", "床なしで屋根不可")
	check(GameState.place_building("floor", Vector2i(25, 0)) != "", "範囲外不可")


func test_building_cost_and_refund() -> void:
	GameState.storage.load_data({"wood": 3})
	check(GameState.place_building("floor", Vector2i(0, 0)) == "", "床設置")
	check(GameState.storage.count_of("wood") == 1, "木材2消費")
	check(GameState.place_building("floor", Vector2i(1, 0)) == "素材が足りない", "素材不足")
	check(GameState.remove_building(Vector2i(0, 0)) == "", "撤去")
	check(GameState.storage.count_of("wood") == 2, "50%回収")
	check(GameState.remove_building(Vector2i(0, 0)) != "", "空マスは撤去不可")


func test_crafting() -> void:
	GameState.storage.load_data({"wood": 20, "stone": 5, "grass": 10, "iron": 4})
	check(GameState.craft("axe") == "作業台が必要", "作業台なしでは製作不可")
	GameState.place_building("floor", Vector2i(5, 5))
	GameState.place_building("workbench", Vector2i(5, 5))
	check(GameState.craft("weapon") == "", "武器製作")
	check(GameState.storage.count_of("weapon") == 1 and GameState.storage.count_of("iron") == 2, "道具は保管庫へ、素材消費")
	check(GameState.carry_out("weapon") == 1, "持ち出し")
	check(GameState.carry.count_of("weapon") == 1, "持ち物に武器")


# --- セーブ・ロード -----------------------------------------------------------

func test_save_load_roundtrip() -> void:
	GameState.storage.load_data({"wood": 50, "stone": 5})
	GameState.place_building("floor", Vector2i(4, 4))
	GameState.place_building("chest", Vector2i(4, 4))
	var run := GameState.start_run("akihabara", 99)
	run.move_dir(Vector2i.RIGHT)
	run.inventory.add("cable", 2)
	var snapshot := run.to_data()
	SaveManager.save_all()
	GameState.new_game()
	check(GameState.run == null, "リセット")
	SaveManager.load_game()
	check(GameState.build.get_part("object", Vector2i(4, 4)) == "chest", "建築物の復元")
	check(GameState.storage.count_of("wood") == 50 - 2 - 3, "保管素材の復元")
	check(GameState.run != null, "探索状態の復元")
	if GameState.run != null:
		var r := GameState.run
		check(r.player_pos == run.player_pos and r.turn == run.turn and r.hp == run.hp, "位置・ターン・HP")
		check(r.map.tiles == run.map.tiles, "マップ")
		check(r.map.explored == run.map.explored, "探索済み領域")
		check(r.enemies.size() == run.enemies.size(), "敵")
		check(r.inventory.count_of("cable") == 2, "インベントリ")
		check(r.rng.state == run.rng.state, "乱数状態")
		check(JSON.stringify(r.to_data()) == JSON.stringify(snapshot), "探索データ全体が一致")


func test_export_import() -> void:
	GameState.storage.load_data({"wood": 7})
	var text := SaveManager.export_to_string()
	GameState.storage.load_data({"wood": 1})
	check(SaveManager.import_from_string(text), "インポート成功")
	check(GameState.storage.count_of("wood") == 7, "インポート内容")
	check(not SaveManager.import_from_string("{broken"), "不正データは拒否")
	check(not SaveManager.import_from_string(JSON.stringify({"version": 999, "base": {}})), "未来のバージョンは拒否")
	check(GameState.storage.count_of("wood") == 7, "失敗時は状態を変更しない")
