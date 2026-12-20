class_name PlayerAnimator
extends RefCounted
## 主人公スプライトのアニメーション状態（表示専用）。
## MapView が毎フレーム update() を呼び、frame_region() などで描画情報を受け取る。

const TEXTURE: Texture2D = preload("res://assets/characters/player_anim.png")
## アトラス 1 コマの大きさ。全コマ共通で、足元が ANCHOR に揃えてある。
const FRAME_SIZE := Vector2(324, 184)
const ANCHOR := Vector2(162, 182)
## 待機時の体の高さ（px）。これをマスの高さに合わせて拡大縮小する。
const BODY_HEIGHT := 162.0
## row: アトラスの行, frames: 使う列, loop: 繰り返すか, hold: 最終コマで止めるか
const ANIMS := {
	"idle": {"row": 0, "frames": [0, 1, 2, 3], "fps": 3.0, "loop": true},
	"walk": {"row": 1, "frames": [0, 1, 2, 3, 4], "fps": 14.0, "loop": true},
	"attack": {"row": 2, "frames": [0, 1, 2, 3, 4], "fps": 16.0},
	"hurt": {"row": 3, "frames": [0, 1], "fps": 8.0},
	"down": {"row": 3, "frames": [0, 1, 2], "fps": 6.0, "hold": true},
}
## 横向き素材（右向き）のアニメ。左向き時は反転する。
const DIRECTIONAL := ["walk", "attack"]
## 1 マス移動の補間時間と、移動後に歩きアニメを続ける時間。
const MOVE_SECONDS := 0.12
const WALK_LINGER_SECONDS := 0.2

var current: String = "idle"
var facing_left: bool = false
var _time: float = 0.0
var _queue: Array[String] = []
var _walk_left: float = 0.0
## 描画位置のずれ（マス単位）。移動直後は移動元側にずれ、0 へ近づく。
var _offset: Vector2 = Vector2.ZERO
var _last_frame: int = -1


## 1 回だけ再生するアニメを要求する。再生中の単発アニメがあれば後ろに並べる。
func play(anim: String) -> void:
	if not ANIMS.has(anim) or current == "down":
		return
	if anim == "down":
		_queue.erase("hurt")
		if current == "hurt":
			_start(anim)
			return
	if _is_one_shot(current) and not _is_finished():
		_queue.append(anim)
	else:
		_start(anim)


## 主人公が delta マス移動した。
func on_move(delta: Vector2i) -> void:
	face(delta)
	_offset -= Vector2(delta)
	_walk_left = MOVE_SECONDS + WALK_LINGER_SECONDS
	if current == "idle":
		_start("walk")


## dir の向きを向く（左右成分のみ反映）。
func face(dir: Vector2i) -> void:
	if dir.x != 0:
		facing_left = dir.x < 0


## 時間を進める。再描画が必要なら true。
func update(delta: float) -> bool:
	_time += delta
	var dirty := false
	if _offset != Vector2.ZERO:
		var step := delta / MOVE_SECONDS
		_offset = _offset.move_toward(Vector2.ZERO, maxf(step, step * _offset.length()))
		dirty = true
	if _walk_left > 0.0:
		_walk_left -= delta
	if current == "walk" and _walk_left <= 0.0:
		_start("idle")
	elif _is_one_shot(current) and _is_finished():
		if not _queue.is_empty():
			_start(_queue.pop_front())
		elif not ANIMS[current].get("hold", false):
			_start("walk" if _walk_left > 0.0 else "idle")
	var f := _frame_index()
	if f != _last_frame:
		_last_frame = f
		dirty = true
	return dirty


func frame_region() -> Rect2:
	var spec: Dictionary = ANIMS[current]
	var frames: Array = spec["frames"]
	var col := int(frames[_frame_index()])
	return Rect2(Vector2(col, int(spec["row"])) * FRAME_SIZE, FRAME_SIZE)


func offset_cells() -> Vector2:
	return _offset


func flipped() -> bool:
	return facing_left and current in DIRECTIONAL


func modulate() -> Color:
	return Color(1.0, 0.55, 0.55) if current == "hurt" else Color.WHITE


func _start(anim: String) -> void:
	current = anim
	_time = 0.0
	_last_frame = -1


func _is_one_shot(anim: String) -> bool:
	return not ANIMS[anim].get("loop", false)


func _is_finished() -> bool:
	var spec: Dictionary = ANIMS[current]
	return _time * float(spec["fps"]) >= (spec["frames"] as Array).size()


func _frame_index() -> int:
	var spec: Dictionary = ANIMS[current]
	var count := (spec["frames"] as Array).size()
	var i := int(_time * float(spec["fps"]))
	if spec.get("loop", false):
		return i % count
	return mini(i, count - 1)
