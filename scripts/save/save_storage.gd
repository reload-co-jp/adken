class_name SaveStorage
extends RefCounted
## セーブデータの保存先を抽象化する。
## Web: user:// はブラウザの永続ストレージ（IndexedDB）に対応付けられる。
## iOS / Android / PC: user:// はアプリのローカル領域。
## 将来クラウド等へ差し替える場合はこのクラスを継承して read/write/remove を上書きする。

const ROOT := "user://"


func read_text(key: String) -> String:
	var path := _path(key)
	if not FileAccess.file_exists(path):
		return ""
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("セーブ読み込み失敗: %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return ""
	return file.get_as_text()


## 一時ファイルに書いてから置き換え、書き込み中断によるデータ破損を防ぐ。
func write_text(key: String, text: String) -> bool:
	var path := _path(key)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("セーブ書き込み失敗: %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(text)
	file.close()
	var dir := DirAccess.open(ROOT)
	if dir == null:
		return false
	if dir.file_exists(key):
		dir.remove(key)
	return dir.rename(key + ".tmp", key) == OK


func remove(key: String) -> void:
	var dir := DirAccess.open(ROOT)
	if dir != null and dir.file_exists(key):
		dir.remove(key)


func exists(key: String) -> bool:
	return FileAccess.file_exists(_path(key))


func _path(key: String) -> String:
	return ROOT + key
