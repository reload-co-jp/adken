class_name MaterialStorage
extends RefCounted
## 拠点の保管領域（収納箱）。MVP では容量制限なし。死亡しても失われない。

signal changed

var counts: Dictionary = {}  # item_id -> int


func count_of(id: String) -> int:
	return int(counts.get(id, 0))


func add(id: String, count: int) -> void:
	if count <= 0:
		return
	counts[id] = count_of(id) + count
	changed.emit()


func remove(id: String, count: int) -> bool:
	if count_of(id) < count:
		return false
	counts[id] = count_of(id) - count
	if int(counts[id]) <= 0:
		counts.erase(id)
	changed.emit()
	return true


func has_all(cost: Dictionary) -> bool:
	for id: String in cost:
		if count_of(id) < int(cost[id]):
			return false
	return true


func consume(cost: Dictionary) -> bool:
	if not has_all(cost):
		return false
	for id: String in cost:
		counts[id] = count_of(id) - int(cost[id])
		if int(counts[id]) <= 0:
			counts.erase(id)
	changed.emit()
	return true


## データ定義順に並べた {id, count} の配列。
func sorted_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id: String in GameData.items:
		if count_of(id) > 0:
			result.append({"id": id, "count": count_of(id)})
	for id: String in counts:
		if not GameData.items.has(id) and count_of(id) > 0:
			result.append({"id": id, "count": count_of(id)})
	return result


func to_data() -> Dictionary:
	return counts.duplicate()


func load_data(data: Dictionary) -> void:
	counts.clear()
	for id: String in data:
		var n := int(data[id])
		if n > 0:
			counts[id] = n
	changed.emit()
