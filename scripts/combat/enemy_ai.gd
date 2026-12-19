class_name EnemyAI
extends RefCounted
## 予測可能なルールで敵の行動を決める。
## - flee : 視界内のプレイヤーから距離を取る。逃げ場がなく隣接していれば攻撃。
## - chase: 視界内のプレイヤーへ最短経路で近づき、隣接していれば攻撃。
## speed が 2 以上の敵は speed ターンに1回だけ行動する（大型の敵）。

enum Action { NONE, MOVE, ATTACK }


class Decision:
	var action: Action = Action.NONE
	var target: Vector2i


## occupied(p) は他の敵などで埋まっているマスなら true を返す Callable。
static func decide(enemy: EnemyState, player_pos: Vector2i, m: DungeonMap, occupied: Callable) -> Decision:
	var result := Decision.new()
	var d: Dictionary = enemy.def()
	enemy.turn_counter += 1
	var speed := maxi(1, int(d.get("speed", 1)))
	if enemy.turn_counter % speed != 0:
		return result
	var dist := _manhattan(enemy.pos, player_pos)
	var sight := int(d.get("sight", 5))
	if dist > sight:
		return result
	var walkable := func(p: Vector2i) -> bool:
		return m.is_free(p) and p != player_pos and not occupied.call(p)

	match str(d.get("behavior", "chase")):
		"flee":
			var best := enemy.pos
			var best_dist := dist
			for dir in DungeonMap.DIRS:
				var n := enemy.pos + dir
				if not walkable.call(n):
					continue
				var nd := _manhattan(n, player_pos)
				if nd > best_dist:
					best = n
					best_dist = nd
			if best != enemy.pos:
				result.action = Action.MOVE
				result.target = best
			elif dist == 1:
				result.action = Action.ATTACK
				result.target = player_pos
		_:
			if dist == 1:
				result.action = Action.ATTACK
				result.target = player_pos
				return result
			var passable := func(p: Vector2i) -> bool:
				return m.is_free(p) and not occupied.call(p)
			var path := m.find_path(enemy.pos, player_pos, passable)
			if path.size() >= 2 and walkable.call(path[0]):
				result.action = Action.MOVE
				result.target = path[0]
	return result


static func _manhattan(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)
