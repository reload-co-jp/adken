class_name DungeonMap
extends RefCounted
## 探索マップの地形・設置物・探索済み領域を保持する。グリッド座標が基本単位。

const DIRS: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var width: int
var height: int
var tile_defs: Dictionary = {}       # tile id -> 定義（街データ由来）
var tiles: PackedStringArray = []    # index = y * width + x
var objects: Dictionary = {}         # Vector2i -> resource node id
var conveyors: Dictionary = {}       # Vector2i -> Vector2i（押し出し方向）
var explored: PackedByteArray = []
var entrance: Vector2i = Vector2i.ZERO


func _init(w: int = 15, h: int = 15, defs: Dictionary = {}) -> void:
	width = w
	height = h
	tile_defs = defs
	tiles.resize(w * h)
	tiles.fill("wall")
	explored.resize(w * h)
	explored.fill(0)


func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < width and p.y < height


func idx(p: Vector2i) -> int:
	return p.y * width + p.x


func get_tile(p: Vector2i) -> String:
	if not in_bounds(p):
		return "wall"
	return tiles[idx(p)]


func set_tile(p: Vector2i, tile_id: String) -> void:
	if in_bounds(p):
		tiles[idx(p)] = tile_id


func tile_def(p: Vector2i) -> Dictionary:
	return tile_defs.get(get_tile(p), {})


func is_terrain_passable(p: Vector2i) -> bool:
	if not in_bounds(p):
		return false
	return bool(tile_def(p).get("passable", false))


## 地形が通行可能かつ設置物がない。
func is_free(p: Vector2i) -> bool:
	return is_terrain_passable(p) and not objects.has(p)


func blocks_sight(p: Vector2i) -> bool:
	return not is_terrain_passable(p)


func is_explored(p: Vector2i) -> bool:
	return in_bounds(p) and explored[idx(p)] != 0


func mark_explored(p: Vector2i) -> void:
	if in_bounds(p):
		explored[idx(p)] = 1


## from から見通せるマスの集合（Bresenham による簡易視線判定）。
func visible_cells(from: Vector2i, radius: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var r2 := radius * radius + radius
	for y in range(from.y - radius, from.y + radius + 1):
		for x in range(from.x - radius, from.x + radius + 1):
			var p := Vector2i(x, y)
			if not in_bounds(p):
				continue
			var d := p - from
			if d.x * d.x + d.y * d.y > r2:
				continue
			if has_line_of_sight(from, p):
				result.append(p)
	return result


func has_line_of_sight(a: Vector2i, b: Vector2i) -> bool:
	var x0 := a.x
	var y0 := a.y
	var dx := absi(b.x - a.x)
	var dy := -absi(b.y - a.y)
	var sx := 1 if a.x < b.x else -1
	var sy := 1 if a.y < b.y else -1
	var err := dx + dy
	while true:
		if x0 == b.x and y0 == b.y:
			return true
		var here := Vector2i(x0, y0)
		if here != a and blocks_sight(here):
			return false
		var e2 := 2 * err
		if e2 >= dy:
			err += dy
			x0 += sx
		if e2 <= dx:
			err += dx
			y0 += sy
	return true


## 幅優先探索で start から到達可能なマスと距離を返す。blocked は追加の通行不可マス。
func bfs_distances(start: Vector2i, passable: Callable) -> Dictionary:
	var dist: Dictionary = {start: 0}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		for d in DIRS:
			var n := cur + d
			if dist.has(n) or not in_bounds(n):
				continue
			if not passable.call(n):
				continue
			dist[n] = int(dist[cur]) + 1
			queue.append(n)
	return dist


## start から goal までの経路（start を含まない）。見つからなければ空配列。
func find_path(start: Vector2i, goal: Vector2i, passable: Callable) -> Array[Vector2i]:
	var came: Dictionary = {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		if cur == goal:
			break
		for d in DIRS:
			var n := cur + d
			if came.has(n) or not in_bounds(n):
				continue
			if n != goal and not passable.call(n):
				continue
			came[n] = cur
			queue.append(n)
	if not came.has(goal):
		return []
	var path: Array[Vector2i] = []
	var step := goal
	while step != start:
		path.push_front(step)
		step = came[step]
	return path


func cells_of(tile_id: String) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for y in height:
		for x in width:
			if tiles[y * width + x] == tile_id:
				result.append(Vector2i(x, y))
	return result


func to_data() -> Dictionary:
	var obj_list: Array = []
	for p: Vector2i in objects:
		obj_list.append([p.x, p.y, objects[p]])
	var conv_list: Array = []
	for p: Vector2i in conveyors:
		var d: Vector2i = conveyors[p]
		conv_list.append([p.x, p.y, d.x, d.y])
	return {
		"width": width,
		"height": height,
		"tiles": Array(tiles),
		"objects": obj_list,
		"conveyors": conv_list,
		"explored": Marshalls.raw_to_base64(explored),
		"entrance": [entrance.x, entrance.y],
	}


static func from_data(data: Dictionary, defs: Dictionary) -> DungeonMap:
	var m := DungeonMap.new(int(data["width"]), int(data["height"]), defs)
	var tile_list: Array = data.get("tiles", [])
	for i in mini(tile_list.size(), m.tiles.size()):
		m.tiles[i] = str(tile_list[i])
	for entry: Array in data.get("objects", []):
		m.objects[Vector2i(int(entry[0]), int(entry[1]))] = str(entry[2])
	for entry: Array in data.get("conveyors", []):
		m.conveyors[Vector2i(int(entry[0]), int(entry[1]))] = Vector2i(int(entry[2]), int(entry[3]))
	var raw := Marshalls.base64_to_raw(str(data.get("explored", "")))
	if raw.size() == m.explored.size():
		m.explored = raw
	var e: Array = data.get("entrance", [0, 0])
	m.entrance = Vector2i(int(e[0]), int(e[1]))
	return m
