extends Node
## 共通のセーブ管理インターフェース。Autoload 名: SaveManager
## - base: 拠点・保管素材・持ち物・解放状況（永続）
## - run : 探索中の状態（中断・再開用。死亡/帰還で破棄）
## 両方を1つのエンベロープ {version, saved_at, base, run} にまとめてエクスポート可能にする。

const SAVE_VERSION := 1
const BASE_KEY := "save_base.json"
const RUN_KEY := "save_run.json"

var storage: SaveStorage = SaveStorage.new()


func _ready() -> void:
	load_game()


func _notification(what: int) -> void:
	# タブ切り替え・フォーカス喪失・アプリ中断・終了時に安全に保存する
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST:
			save_all()


func save_all() -> void:
	save_base()
	save_run()


func save_base() -> void:
	storage.write_text(BASE_KEY, JSON.stringify(_wrap(GameState.base_to_data())))


func save_run() -> void:
	if GameState.run == null or GameState.run.finished:
		storage.remove(RUN_KEY)
		return
	storage.write_text(RUN_KEY, JSON.stringify(_wrap(GameState.run.to_data())))


func clear_run() -> void:
	storage.remove(RUN_KEY)


func load_game() -> void:
	var base := _unwrap(storage.read_text(BASE_KEY))
	if base.is_empty():
		GameState.new_game()
		return
	GameState.load_base_data(base)
	var run_data := _unwrap(storage.read_text(RUN_KEY))
	if not run_data.is_empty():
		GameState.restore_run(run_data)


func reset_all() -> void:
	storage.remove(BASE_KEY)
	storage.remove(RUN_KEY)
	GameState.new_game()
	save_base()


## エクスポート用: 全データを1つの JSON 文字列にする。
func export_to_string() -> String:
	var run_data: Dictionary = {}
	if GameState.run != null and not GameState.run.finished:
		run_data = GameState.run.to_data()
	return JSON.stringify({
		"version": SAVE_VERSION,
		"saved_at": Time.get_unix_time_from_system(),
		"base": GameState.base_to_data(),
		"run": run_data,
	})


## インポート: 成功で true。不正なデータの場合は現在の状態を変更しない。
func import_from_string(text: String) -> bool:
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return false
	var env: Dictionary = _migrate(parsed)
	if env.is_empty() or not env.get("base") is Dictionary:
		return false
	GameState.load_base_data(env["base"])
	GameState.run = null
	var run_data: Variant = env.get("run", {})
	if run_data is Dictionary and not (run_data as Dictionary).is_empty():
		GameState.restore_run(run_data)
	save_all()
	return true


func _wrap(payload: Dictionary) -> Dictionary:
	return {"version": SAVE_VERSION, "saved_at": Time.get_unix_time_from_system(), "data": payload}


func _unwrap(text: String) -> Dictionary:
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_warning("セーブデータが壊れているため無視します")
		return {}
	var env := _migrate(parsed)
	var data: Variant = env.get("data", {})
	return data if data is Dictionary else {}


## 旧バージョンのセーブデータを現在の形式に変換する。新しすぎるものは読まない。
func _migrate(env: Dictionary) -> Dictionary:
	var version := int(env.get("version", 0))
	if version > SAVE_VERSION:
		push_warning("未対応のセーブバージョン: %d" % version)
		return {}
	# version 1 が最初の形式。将来はここに段階的な変換を追加する。
	env["version"] = SAVE_VERSION
	return env
