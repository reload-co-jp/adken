class_name MapGenerator
extends RefCounted
## 街データの generator 名に応じてマップを生成する。
## 新しい街の生成ルールは _generate_terrain に分岐を追加して拡張する。

class Result:
	var map: DungeonMap
	var enemies: Array[EnemyState] = []


static func generate(city: Dictionary, rng: RandomNumberGenerator) -> Result:
	var size: Array = city.get("map_size", [15, 15])
	var m := DungeonMap.new(int(size[0]), int(size[1]), city.get("tiles", {}))
	var params: Dictionary = city.get("generator_params", {})
	match str(city.get("generator", "shop_maze")):
		"shop_maze":
			_generate_shop_maze(m, params, rng)
		_:
			_generate_shop_maze(m, params, rng)
	_remove_unreachable(m)
	_place_conveyors(m, int(params.get("escalator_count", 0)), rng)
	_place_resources(m, city, rng)
	var result := Result.new()
	result.map = m
	result.enemies = _place_enemies(m, city, rng)
	return result


# --- 秋葉原: 大通り + 路地 + 店舗が連なる電脳迷宮 ---------------------------

static func _generate_shop_maze(m: DungeonMap, params: Dictionary, rng: RandomNumberGenerator) -> void:
	var w := m.width
	var h := m.height
	# 大通り（横・縦を交互に）
	var streets := maxi(1, int(params.get("main_street_count", 2)))
	var street_row := rng.randi_range(3, h - 4)
	for i in streets:
		if i % 2 == 0:
			var row := street_row if i == 0 else rng.randi_range(2, h - 3)
			for x in range(1, w - 1):
				m.set_tile(Vector2i(x, row), "street")
		else:
			var col := rng.randi_range(3, w - 4)
			for y in range(1, h - 1):
				m.set_tile(Vector2i(col, y), "street")
	# 入口: 最初の大通りの西端
	m.entrance = Vector2i(1, street_row)
	m.set_tile(m.entrance, "entrance")

	# 路地: 通路からのランダムウォーク
	for i in int(params.get("alley_count", 6)):
		var carved := _passable_cells(m)
		var cur: Vector2i = carved[rng.randi_range(0, carved.size() - 1)]
		var dir: Vector2i = DungeonMap.DIRS[rng.randi_range(0, 3)]
		var length := rng.randi_range(3, 7)
		for step in length:
			var nxt := cur + dir
			if nxt.x < 1 or nxt.y < 1 or nxt.x > w - 2 or nxt.y > h - 2:
				break
			cur = nxt
			if m.get_tile(cur) == "wall":
				m.set_tile(cur, "alley")
			if rng.randf() < 0.25:
				dir = DungeonMap.DIRS[rng.randi_range(0, 3)]

	# 店舗: 通路に接する矩形を店内に
	var min_s := int(params.get("shop_min_size", 2))
	var max_s := int(params.get("shop_max_size", 4))
	var shops_placed := 0
	var shop_rects: Array[Rect2i] = []
	for attempt in 80:
		if shops_placed >= int(params.get("shop_count", 6)):
			break
		var sw := rng.randi_range(min_s, max_s)
		var sh := rng.randi_range(min_s, max_s)
		var rect := Rect2i(rng.randi_range(1, w - 1 - sw), rng.randi_range(1, h - 1 - sh), sw, sh)
		if not _rect_is_mostly_wall(m, rect) or not _rect_touches_passable(m, rect):
			continue
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				m.set_tile(Vector2i(x, y), "shop")
		shop_rects.append(rect)
		shops_placed += 1

	# 商品棚: 店内に配置（連結性を壊さない場合のみ）
	var shelf_chance := float(params.get("shelf_chance", 0.25))
	for rect in shop_rects:
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var p := Vector2i(x, y)
				if rng.randf() >= shelf_chance:
					continue
				m.set_tile(p, "shelf")
				if not _all_free_reachable(m):
					m.set_tile(p, "shop")


static func _rect_is_mostly_wall(m: DungeonMap, rect: Rect2i) -> bool:
	var walls := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var t := m.get_tile(Vector2i(x, y))
			if t == "entrance" or t == "shop":
				return false
			if t == "wall":
				walls += 1
	return walls * 4 >= rect.size.x * rect.size.y * 3


static func _rect_touches_passable(m: DungeonMap, rect: Rect2i) -> bool:
	for y in range(rect.position.y - 1, rect.end.y + 1):
		for x in range(rect.position.x - 1, rect.end.x + 1):
			var p := Vector2i(x, y)
			if rect.has_point(p):
				continue
			if m.is_terrain_passable(p):
				return true
	return false


# --- 共通処理 -----------------------------------------------------------------

static func _passable_cells(m: DungeonMap) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in m.height:
		for x in m.width:
			var p := Vector2i(x, y)
			if m.is_terrain_passable(p):
				result.append(p)
	return result


static func _remove_unreachable(m: DungeonMap) -> void:
	var reach := m.bfs_distances(m.entrance, m.is_terrain_passable)
	for p in _passable_cells(m):
		if not reach.has(p):
			m.set_tile(p, "wall")


## 設置物を除いた全ての通行可能マスが入口から到達可能か。
static func _all_free_reachable(m: DungeonMap) -> bool:
	var reach := m.bfs_distances(m.entrance, m.is_free)
	for p in _passable_cells(m):
		if m.is_free(p) and not reach.has(p):
			return false
	return true


static func _place_conveyors(m: DungeonMap, count: int, rng: RandomNumberGenerator) -> void:
	if count <= 0 or not m.tile_defs.has("escalator"):
		return
	var candidates: Array[Vector2i] = []
	for p in _passable_cells(m):
		var t := m.get_tile(p)
		if (t == "street" or t == "alley") and (p - m.entrance).length_squared() > 4:
			candidates.append(p)
	_shuffle(candidates, rng)
	var placed := 0
	for p in candidates:
		if placed >= count:
			break
		var dirs := DungeonMap.DIRS.duplicate()
		_shuffle(dirs, rng)
		for d: Vector2i in dirs:
			var target := p + d
			if m.is_terrain_passable(target) and m.get_tile(target) != "escalator" and target != m.entrance:
				m.set_tile(p, "escalator")
				m.conveyors[p] = d
				placed += 1
				break


static func _place_resources(m: DungeonMap, city: Dictionary, rng: RandomNumberGenerator) -> void:
	var table: Array = city.get("resource_table", [])
	if table.is_empty():
		return
	var range_arr: Array = city.get("resource_count", [8, 12])
	var target := rng.randi_range(int(range_arr[0]), int(range_arr[1]))
	var near := m.bfs_distances(m.entrance, m.is_terrain_passable)
	var placed := 0
	for attempt in target * 20:
		if placed >= target:
			break
		var entry: Dictionary = _weighted_pick(table, rng)
		var where := str(entry.get("where", "any"))
		var candidates: Array[Vector2i] = []
		for p in _passable_cells(m):
			if not m.is_free(p) or m.get_tile(p) in ["entrance", "escalator"]:
				continue
			if int(near.get(p, 0)) < 2:
				continue
			if where != "any" and m.get_tile(p) != where:
				continue
			candidates.append(p)
		if candidates.is_empty():
			continue
		var pos: Vector2i = candidates[rng.randi_range(0, candidates.size() - 1)]
		m.objects[pos] = str(entry["node"])
		if _all_free_reachable(m):
			placed += 1
		else:
			m.objects.erase(pos)


static func _place_enemies(m: DungeonMap, city: Dictionary, rng: RandomNumberGenerator) -> Array[EnemyState]:
	var result: Array[EnemyState] = []
	var table: Array = city.get("enemy_table", [])
	if table.is_empty():
		return result
	var range_arr: Array = city.get("enemy_count", [3, 5])
	var count := rng.randi_range(int(range_arr[0]), int(range_arr[1]))
	var min_dist := int(city.get("enemy_min_distance", 5))
	var dist := m.bfs_distances(m.entrance, m.is_free)
	var candidates: Array[Vector2i] = []
	for p: Vector2i in dist:
		if int(dist[p]) >= min_dist and not m.conveyors.has(p):
			candidates.append(p)
	_shuffle(candidates, rng)
	for i in mini(count, candidates.size()):
		var entry: Dictionary = _weighted_pick(table, rng)
		result.append(EnemyState.spawn(str(entry["enemy"]), candidates[i]))
	return result


static func _weighted_pick(table: Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for entry: Dictionary in table:
		total += float(entry.get("weight", 1))
	var roll := rng.randf() * total
	for entry: Dictionary in table:
		roll -= float(entry.get("weight", 1))
		if roll <= 0.0:
			return entry
	return table[table.size() - 1]


static func _shuffle(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
