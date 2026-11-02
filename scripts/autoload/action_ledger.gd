extends Node
## 选择账本：记录玩家这一局的所有语义化行动与选择。
## 设计意图：
## 1. 事件池、NPC 命运、世界标签都能查询账本，形成"选择 -> 影响 -> 新选择"的闭环；
## 2. 死亡时可用于生成"人生回顾"；
## 3. 所有写入都是追加式，便于调试与后续做复盘/回放。

## 账本条目列表；每条是一个 Dictionary。
var _entries: Array[Dictionary] = []

## 标签出现次数缓存：tag -> count，用于事件权重加权。
var _tag_counts: Dictionary = {}

## 账本条目上限：超出时丢弃最早的，并同步扣减标签计数。
## 一生 100 年约 100 条事件，300 条足以覆盖多局调试，同时保证内存有界。
const MAX_ENTRIES := 300


## 清空一局账本，在新人生开始时调用。
func clear() -> void:
	_entries.clear()
	_tag_counts.clear()


## 记录一条结构化条目。
## entry 必须包含 action_type；year 缺省时取当前玩家年龄。
func record_entry(entry: Dictionary) -> void:
	var record := entry.duplicate(true)
	if not record.has("year"):
		record["year"] = GameState.age
	if not record.has("action_type"):
		record["action_type"] = "event_choice"

	_entries.append(record)

	# 统计标签热度：标签是跨系统的"语义货币"。
	for tag in record.get("tags", []):
		var key := str(tag)
		_tag_counts[key] = int(_tag_counts.get(key, 0)) + 1

	# 超出上限时丢弃最早的条目，并把它贡献的标签热度扣回。
	while _entries.size() > MAX_ENTRIES:
		var removed: Dictionary = _entries.pop_front()
		for tag in removed.get("tags", []):
			var key := str(tag)
			var current := int(_tag_counts.get(key, 0)) - 1
			if current <= 0:
				_tag_counts.erase(key)
			else:
				_tag_counts[key] = current

	EventBus.ledger_entry_added.emit(record)


## 记录非事件动作（交谈、查看 NPC 等），保持与事件选择同构。
func record_action(action_type: String, payload: Dictionary) -> void:
	var entry := payload.duplicate(true)
	entry["action_type"] = action_type
	record_entry(entry)


## 某标签在本局出现的次数。
func tag_heat(tag: String) -> int:
	return int(_tag_counts.get(tag, 0))


func has_tag(tag: String) -> bool:
	return tag_heat(tag) > 0


## 返回深拷贝，避免外部修改内部账本。
func get_entries() -> Array[Dictionary]:
	return _entries.duplicate(true)


## 死亡回顾：取最近 limit 条"事件选择"。
func build_review(limit: int = 6) -> Array[Dictionary]:
	var review: Array[Dictionary] = []
	for i in range(_entries.size() - 1, -1, -1):
		if _entries[i].get("action_type", "") != "event_choice":
			continue
		review.append({
			"year": int(_entries[i].get("year", 0)),
			"event_title": str(_entries[i].get("event_title", "")),
			"choice_text": str(_entries[i].get("choice_text", ""))
		})
		if review.size() >= limit:
			break
	return review


## 返回最近 limit 条事件选择的标题与选项文字，供生成器反向引用。
## 只取有 event_title 的条目，避免交谈等动作污染叙事。
func recent_choices(limit: int = 8) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for i in range(_entries.size() - 1, -1, -1):
		var entry: Dictionary = _entries[i]
		if entry.get("action_type", "") != "event_choice":
			continue
		var title := str(entry.get("event_title", ""))
		if title.is_empty():
			continue
		result.append({
			"year": int(entry.get("year", 0)),
			"event_title": title,
			"choice_text": str(entry.get("choice_text", ""))
		})
		if result.size() >= limit:
			break
	return result
