class_name Inventory
extends RefCounted
## スロット制インベントリ。素材・食料は同種スタック、道具は1スロット1個。

signal changed

var capacity: int
var max_stack: int
var slots: Array[Dictionary] = []  # 空スロットは {}。使用中は {"id": String, "count": int}


func _init(slot_count: int = 10, stack_limit: int = 99) -> void:
	capacity = slot_count
	max_stack = stack_limit
	slots.resize(capacity)
	for i in capacity:
		slots[i] = {}


func clear() -> void:
	for i in capacity:
		slots[i] = {}
	changed.emit()


func is_empty() -> bool:
	for slot in slots:
		if not slot.is_empty():
			return false
	return true


func free_slot_count() -> int:
	var n := 0
	for slot in slots:
		if slot.is_empty():
			n += 1
	return n


## 追加可能な個数を返す（実際には追加しない）。
func addable_amount(id: String, count: int) -> int:
	var remaining := count
	var stackable := _stackable(id)
	if stackable:
		for slot in slots:
			if not slot.is_empty() and slot["id"] == id:
				remaining -= mini(remaining, max_stack - int(slot["count"]))
				if remaining <= 0:
					return count
	for slot in slots:
		if slot.is_empty():
			remaining -= mini(remaining, max_stack if stackable else 1)
			if remaining <= 0:
				return count
	return count - remaining


func can_add(id: String, count: int = 1) -> bool:
	return addable_amount(id, count) >= count


## 可能な限り追加し、追加できた個数を返す。
func add(id: String, count: int = 1) -> int:
	var remaining := count
	var stackable := _stackable(id)
	if stackable:
		for slot in slots:
			if remaining <= 0:
				break
			if not slot.is_empty() and slot["id"] == id:
				var space := max_stack - int(slot["count"])
				var put := mini(space, remaining)
				slot["count"] = int(slot["count"]) + put
				remaining -= put
	for i in capacity:
		if remaining <= 0:
			break
		if slots[i].is_empty():
			var put := mini(remaining, max_stack if stackable else 1)
			slots[i] = {"id": id, "count": put}
			remaining -= put
	if remaining != count:
		changed.emit()
	return count - remaining


func count_of(id: String) -> int:
	var total := 0
	for slot in slots:
		if not slot.is_empty() and slot["id"] == id:
			total += int(slot["count"])
	return total


func remove(id: String, count: int = 1) -> bool:
	if count_of(id) < count:
		return false
	var remaining := count
	for i in range(capacity - 1, -1, -1):
		if remaining <= 0:
			break
		var slot := slots[i]
		if slot.is_empty() or slot["id"] != id:
			continue
		var take := mini(remaining, int(slot["count"]))
		slot["count"] = int(slot["count"]) - take
		remaining -= take
		if int(slot["count"]) <= 0:
			slots[i] = {}
	changed.emit()
	return true


## 指定スロットから count 個取り除き、取り除いた内容を返す。
func take_from_slot(index: int, count: int = -1) -> Dictionary:
	if index < 0 or index >= capacity or slots[index].is_empty():
		return {}
	var slot := slots[index]
	var take := int(slot["count"]) if count < 0 else mini(count, int(slot["count"]))
	slot["count"] = int(slot["count"]) - take
	var result := {"id": slot["id"], "count": take}
	if int(slot["count"]) <= 0:
		slots[index] = {}
	changed.emit()
	return result


func has_tool(tool_type: String) -> bool:
	for slot in slots:
		if slot.is_empty():
			continue
		if str(GameData.get_item(slot["id"]).get("tool_type", "")) == tool_type:
			return true
	return false


## 所持中の武器の攻撃力（最も高いもの）。なければ素手攻撃力。
func best_attack(bare_hand: int) -> int:
	var best := bare_hand
	for slot in slots:
		if slot.is_empty():
			continue
		var item := GameData.get_item(slot["id"])
		if str(item.get("tool_type", "")) == "weapon":
			best = maxi(best, int(item.get("attack", bare_hand)))
	return best


## 全アイテムを {id: count} にまとめる。
func totals() -> Dictionary:
	var result: Dictionary = {}
	for slot in slots:
		if slot.is_empty():
			continue
		result[slot["id"]] = int(result.get(slot["id"], 0)) + int(slot["count"])
	return result


func to_data() -> Array:
	var result: Array = []
	for slot in slots:
		result.append(slot.duplicate())
	return result


func load_data(data: Array) -> void:
	for i in capacity:
		slots[i] = {}
	for i in mini(capacity, data.size()):
		var entry: Variant = data[i]
		if entry is Dictionary and not (entry as Dictionary).is_empty():
			slots[i] = {"id": str(entry["id"]), "count": int(entry["count"])}
	changed.emit()


func _stackable(id: String) -> bool:
	return GameData.is_stackable(id)
