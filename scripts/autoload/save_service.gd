extends Node
## 存档服务：本地排行榜 + 每局人生日志。
## 排行榜按"享年"从大到小排序；日志保留完整账本，便于复盘玩家的每个选择。

const LEADERBOARD_PATH := "user://leaderboard.json"
const RUN_DIR := "user://runs"
const LEADERBOARD_VERSION := 1

var _entries: Array[Dictionary] = []

## 冒烟测试等场景可关闭持久化，避免污染玩家真实排行榜。
var persistence_enabled: bool = true


func _ready() -> void:
	_load_leaderboard()
	EventBus.player_died.connect(_on_player_died)


func _on_player_died(summary: Dictionary) -> void:
	if not persistence_enabled:
		return

	add_entry(summary)
	_save_run(summary)


func add_entry(summary: Dictionary) -> void:
	var entry := {
		"player_name": str(summary.get("player_name", "无名者")),
		"age": int(summary.get("age", 0)),
		"cause": str(summary.get("cause", "")),
		"epitaph": str(summary.get("epitaph", "")),
		"lifespan_cap": int(summary.get("lifespan_cap", 0)),
		"seed": int(summary.get("seed", 0)),
		"timestamp": int(summary.get("timestamp", Time.get_unix_time_from_system())),
		"stats": summary.get("stats", {})
	}

	_entries.append(entry)
	_entries.sort_custom(_sort_by_age_desc)

	var limit := int(ConfigService.get_value("leaderboard_size", 20))
	while _entries.size() > limit:
		_entries.pop_back()

	_write_leaderboard()
	EventBus.leaderboard_updated.emit(get_leaderboard())


## 年龄降序；同年龄时先离世者排前（记录更早）。
func _sort_by_age_desc(a: Dictionary, b: Dictionary) -> bool:
	if int(a.get("age", 0)) != int(b.get("age", 0)):
		return int(a.get("age", 0)) > int(b.get("age", 0))
	return int(a.get("timestamp", 0)) < int(b.get("timestamp", 0))


func get_leaderboard() -> Array[Dictionary]:
	return _entries.duplicate(true)


func _load_leaderboard() -> void:
	_entries.clear()
	if not FileAccess.file_exists(LEADERBOARD_PATH):
		return

	var text := FileAccess.get_file_as_string(LEADERBOARD_PATH)
	var root: Variant = JSON.parse_string(text)
	if not (root is Dictionary):
		push_warning("排行榜文件损坏，已忽略：%s" % LEADERBOARD_PATH)
		return

	var raw_entries: Variant = root.get("entries", [])
	if not (raw_entries is Array):
		return

	for raw in raw_entries:
		if raw is Dictionary:
			_entries.append(raw.duplicate(true))
	_entries.sort_custom(_sort_by_age_desc)


func _write_leaderboard() -> void:
	# 冒烟测试等场景关闭持久化时，仍允许在内存中验证排序，但不落盘。
	if not persistence_enabled:
		return
	var file := FileAccess.open(LEADERBOARD_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("无法写入排行榜：%s" % LEADERBOARD_PATH)
		return
	file.store_string(JSON.stringify({
		"version": LEADERBOARD_VERSION,
		"entries": _entries
	}, "\t"))


## 每局完整日志：总结 + 全量账本。文件名带时间戳与种子，便于区分。
func _save_run(summary: Dictionary) -> void:
	var user_dir := DirAccess.open("user://")
	if user_dir == null:
		return
	if not user_dir.dir_exists("runs"):
		user_dir.make_dir("runs")

	var file_name := "run_%d_%d.json" % [
		int(summary.get("timestamp", Time.get_unix_time_from_system())),
		int(summary.get("seed", 0))
	]
	var file := FileAccess.open(RUN_DIR.path_join(file_name), FileAccess.WRITE)
	if file == null:
		push_warning("无法写入人生日志：%s" % file_name)
		return

	file.store_string(JSON.stringify({
		"version": LEADERBOARD_VERSION,
		"summary": summary,
		"ledger": ActionLedger.get_entries()
	}, "\t"))
