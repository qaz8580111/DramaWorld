extends Node
## 隐患因子账本：把玩家的危险选择、结怨的仇家、落下的病根，登记成"悬在头顶的隐患"。
##
## 设计意图（死神来了式连锁）：
## - 单个隐患几乎不致命；危机事件到来时，匹配的隐患越多，致死概率越高；
## - 致死叙述会回溯隐患的来源事件与当年的选择，让死亡呈现"多个偶然叠加"的化学反应；
## - 隐患有存活期，到期自动消散；仇家隐患由 NPC 仇恨自动生成，好感回升后自然过期。
##
## 数据来源：
##   1. 事件选项的 hazard_grants 字段（EventDirector 结算时登记）；
##   2. 每年扫描高仇恨 NPC，自动生成"仇家"隐患。
## 隐患本身不直接杀人，它只在危机事件的致死判定里放大概率、并提供叙事素材。

var _hazards: Array[Dictionary] = []
var _rng: RandomNumberGenerator
## 累计登记过的隐患数（含已消散），供冒烟测试观察系统是否运转。
var registered_count: int = 0


func _ready() -> void:
	# 每年推进时清理过期隐患，并扫描 NPC 仇恨生成仇家隐患。
	EventBus.year_advanced.connect(_on_year_advanced)


## 新一局：清空隐患并重置随机流。由 EventDirector.reset_run() 统一调用。
func reset_run() -> void:
	_hazards.clear()
	_rng = RNGService.stream("hazards")
	registered_count = 0


## 登记一个由选项埋下的隐患。raw 是选项里的 hazard_grants 条目，entry 是账本记录。
## raw 字段：{name, kind, tags, years, lethality, chance, notice}
func add_hazard(raw: Dictionary, entry: Dictionary) -> void:
	if _rng == null:
		reset_run()

	# 概率门槛：不是每个危险选择都必然留下隐患。
	var chance := clampf(float(raw.get("chance", 0.7)), 0.0, 1.0)
	if _rng.randf() > chance:
		return

	var hazard_name := str(raw.get("name", ""))
	if hazard_name.is_empty():
		return

	var years := _resolve_years(raw.get("years", [3, 8]))
	var tags: Array = []
	var raw_tags: Variant = raw.get("tags", [])
	if raw_tags is Array:
		for tag in raw_tags:
			tags.append(str(tag))

	# 同名隐患不重复登记，只刷新存活期（房梁没修就是没修）。
	for hazard in _hazards:
		if str(hazard.get("name", "")) == hazard_name:
			hazard["expire_age"] = GameState.age + years
			return

	# 上限保护：超出时丢弃最旧的一条，保证危机判定开销可控。
	var max_hazards := int(ConfigService.get_value("peril.hazard_max", 12))
	if _hazards.size() >= max_hazards:
		_hazards.pop_front()

	_hazards.append({
		"name": hazard_name,
		"kind": str(raw.get("kind", "thing")),
		"tags": tags,
		"expire_age": GameState.age + years,
		"lethality": clampi(_resolve_number(raw.get("lethality", [1, 2])), 1, 3),
		"source_event": str(entry.get("event_title", "一件旧事")),
		"source_choice": str(entry.get("choice_text", "当时的那个选择")),
		"created_age": GameState.age,
		"npc_id": ""
	})
	registered_count += 1

	# 给玩家一句隐晦的提示：隐患被看见，才有"早知道"的直播效果。
	var notice := str(raw.get("notice", ""))
	if not notice.is_empty():
		EventBus.world_log_added.emit(notice)


## 返回与给定标签有交集的隐患列表，供致死判定与叙事引用。
func get_matching(tags: Array) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	if tags.is_empty():
		return matched
	for hazard in _hazards:
		var hazard_tags: Array = hazard.get("tags", [])
		for tag in tags:
			if hazard_tags.has(tag):
				matched.append(hazard)
				break
	return matched


## 生成隐患回溯叙事："要溯源的话，得回到 X 年前那场「……」，你那时选了「……」。"
## 致死判定通过时拼在死因后面，形成"多偶然叠加"的完整因果链。
func pick_recall_line(matched: Array[Dictionary]) -> String:
	if matched.is_empty():
		return ""
	if _rng == null:
		reset_run()
	var hazard: Dictionary = matched[_rng.randi_range(0, matched.size() - 1)]
	var years_ago := maxi(1, GameState.age - int(hazard.get("created_age", GameState.age)))
	var source_event := str(hazard.get("source_event", "一件旧事"))
	var source_choice := str(hazard.get("source_choice", ""))
	var npc_id := str(hazard.get("npc_id", ""))

	# 仇家隐患的回溯指向人，而不是选择。
	if not npc_id.is_empty():
		var npc := NpcWorld.get_npc(npc_id)
		var npc_name := str(npc.get("name", hazard.get("name", "那个人")))
		return "而%s，始终没有放下对你的恨。" % npc_name

	if source_choice.is_empty():
		return "这一切，要从 %d 年前那场「%s」说起。" % [years_ago, source_event]
	return "要溯源的话，得回到 %d 年前那场「%s」——你那时选了「%s」。" % [years_ago, source_event, source_choice]


## 每年推进：清理过期隐患，并把高仇恨 NPC 登记为仇家隐患。
func _on_year_advanced(_age: int) -> void:
	if GameState.is_dead:
		return
	_expire_hazards()
	_scan_grudges()


## 到期消散：隐患不是永久的，熬过去就是熬过去了。
func _expire_hazards() -> void:
	var kept: Array[Dictionary] = []
	for hazard in _hazards:
		if int(hazard.get("expire_age", 0)) > GameState.age:
			kept.append(hazard)
	_hazards = kept


## 仇家扫描：好感低于阈值的 NPC 自动成为隐患；好感回升后随过期机制自然清除。
## 这是"NPC 交互致死"的通道——结怨本身不杀人，但它让暴力危机更容易找上你。
func _scan_grudges() -> void:
	var threshold := int(ConfigService.get_value("peril.grudge_opinion", -40))
	var refresh_years := int(ConfigService.get_value("peril.grudge_refresh_years", 3))
	for npc in NpcWorld.npcs.values():
		if not (npc is Dictionary):
			continue
		if int(npc.get("opinion", 0)) > threshold:
			continue
		var npc_id := str(npc.get("id", ""))
		var npc_name := str(npc.get("name", "某人"))

		# 已存在的仇家隐患只刷新存活期，不重复登记。
		var exists := false
		for hazard in _hazards:
			if str(hazard.get("npc_id", "")) == npc_id:
				hazard["expire_age"] = GameState.age + refresh_years
				exists = true
				break
		if exists:
			continue

		var max_hazards := int(ConfigService.get_value("peril.hazard_max", 12))
		if _hazards.size() >= max_hazards:
			_hazards.pop_front()
		_hazards.append({
			"name": "记恨你的%s" % npc_name,
			"kind": "grudge",
			"tags": ["仇怨"],
			"expire_age": GameState.age + refresh_years,
			"lethality": 2,
			"source_event": "结下的怨",
			"source_choice": "",
			"created_age": GameState.age,
			"npc_id": npc_id
		})
		registered_count += 1


func _resolve_years(raw: Variant) -> int:
	return maxi(1, _resolve_number(raw))


func _resolve_number(value: Variant) -> int:
	if value is Array:
		var range_value: Array = value
		if range_value.size() >= 2:
			var low := int(range_value[0])
			var high := int(range_value[1])
			return _rng.randi_range(mini(low, high), maxi(low, high))
		return 1
	if value is float:
		return int(round(float(value)))
	if value is int:
		return int(value)
	return 1


## UI/测试用：返回隐患列表副本。
func get_hazards() -> Array[Dictionary]:
	return _hazards.duplicate(true)


func hazard_count() -> int:
	return _hazards.size()
