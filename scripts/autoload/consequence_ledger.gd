extends Node
## 延迟后果账本：把玩家的选择变成"埋在未来的种子"。
##
## 设计意图：
## - 玩家做选择时，选项会留下一到两个后果种子（欠债、结怨、旧伤、承诺、善缘……）；
## - 种子在若干年后到期，由 EventDirector 取出并交给 EventGenerator 生成一个因果事件；
## - 于是"选择 -> 多年后的事 -> 新的选择"形成不依赖任何外部数据的闭环。
##
## 约束：
## - 同时存在的种子不超过 MAX_PENDING 条，到期才取，避免无限膨胀；
## - 使用独立随机流 "consequences"，同一种子可复现。

## 同时挂起的后果上限。超出时丢弃最早的一条，保证每年事件量可控。
const MAX_PENDING := 16

## 标签 -> 后果类型：选项没有显式后果时，按标签自动推导，保证闭环不会断。
const TAG_KIND_MAP := {
	"冒险": "opportunity",
	"负债": "debt",
	"铺张": "debt",
	"纷争": "enemy",
	"直接": "enemy",
	"隐忍": "regret",
	"回避": "regret",
	"旁观": "regret",
	"善": "favor",
	"情谊": "promise",
	"家庭": "promise",
	"亲情": "promise",
	"学识": "fame",
	"勤劳": "opportunity",
	"硬撑": "injury",
	"怀旧": "grief",
	"思念": "grief",
	"哀悼": "grief",
	"安稳": "", 
	"日常": "",
	"休养": ""
}

var _pending: Array[Dictionary] = []
var _rng: RandomNumberGenerator
## 已经触发过的后果数量，供 UI/测试观察。
var triggered_count: int = 0


## 新一局：清空种子并重置随机流。
func reset_run() -> void:
	_pending.clear()
	_rng = RNGService.stream("consequences")
	triggered_count = 0


## 玩家选择结算后调用：把选项携带的后果种子登记到未来。
func register_choice(choice: EventChoiceDefinition, event: EventDefinition, entry: Dictionary) -> void:
	if choice == null or event == null:
		return
	if _rng == null:
		reset_run()

	var seeds: Array = []
	for seed in choice.consequences:
		if seed is Dictionary:
			seeds.append(seed)

	# 没有显式后果时，按标签推导一个轻量后果，保证"选择 -> 多年后"不断线。
	if seeds.is_empty():
		seeds = _derive_from_tags(choice)

	for seed in seeds:
		_register_seed(seed, event, entry)


func _register_seed(seed: Dictionary, event: EventDefinition, entry: Dictionary) -> void:
	var kind := str(seed.get("kind", ""))
	if kind.is_empty():
		return
	var chance := clampf(float(seed.get("chance", 0.6)), 0.0, 1.0)
	if _rng.randf() > chance:
		return

	var delay := maxi(1, int(seed.get("delay_years", _rng.randi_range(2, 6))))
	var intensity := clampi(int(seed.get("intensity", 1)), 1, 3)
	var due_age := GameState.age + delay

	if _pending.size() >= MAX_PENDING:
		_pending.pop_front()

	var tags: Array = []
	var raw_tags: Variant = seed.get("tags", [])
	if raw_tags is Array:
		for tag in raw_tags:
			tags.append(str(tag))

	_pending.append({
		"kind": kind,
		"due_age": due_age,
		"intensity": intensity,
		"npc_id": str(seed.get("npc_id", "")),
		"tags": tags,
		"source_event_title": str(entry.get("event_title", event.title)),
		"source_choice_text": str(entry.get("choice_text", "")),
		"created_age": GameState.age
	})


## 标签兜底：只对明确有"未来意味"的标签生效，避免日常选择也全部挂账。
func _derive_from_tags(choice: EventChoiceDefinition) -> Array:
	var seeds: Array = []
	for tag in choice.tags:
		var key := str(tag)
		if not TAG_KIND_MAP.has(key):
			continue
		var kind := str(TAG_KIND_MAP[key])
		if kind.is_empty():
			continue
		seeds.append({
			"kind": kind,
			"delay_years": _rng.randi_range(2, 7),
			"intensity": _rng.randi_range(1, 2),
			"chance": 0.4,
			"tags": [key]
		})
		if seeds.size() >= 1:
			break
	return seeds


## 取出一个已经到期的后果；没有则返回空字典。
func take_next_due(age: int) -> Dictionary:
	for i in range(_pending.size()):
		if int(_pending[i].get("due_age", 9999)) > age:
			continue
		var consequence: Dictionary = _pending[i]
		_pending.remove_at(i)
		triggered_count += 1
		return consequence
	return {}


func has_due(age: int) -> bool:
	for item in _pending:
		if int(item.get("due_age", 9999)) <= age:
			return true
	return false


func pending_count() -> int:
	return _pending.size()


## UI/测试用：返回挂起种子的副本。
func get_pending() -> Array[Dictionary]:
	return _pending.duplicate(true)
