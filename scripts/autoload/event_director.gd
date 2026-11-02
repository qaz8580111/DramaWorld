extends Node
## 事件导演：完全由生成器供给事件，负责节奏、暂停时间与结算。
##
## 事件来源只有两种：
##   1. NPC 命运推来的涟漪事件（_forced_queue，元素是 kind + npc 信息）；
##   2. EventGenerator 按当前世界状态生成的常规事件或因果事件。
##
## 不再读取 data/events/*.json，也没有"事件池"这个概念。

## 当生成器意外只给出 3 个选项时补一个中性选项，保证事件卡始终有 4 个选择。
const AUTO_FILL_CHOICES: Array = [
	{
		"id": "auto_fill",
		"text": "静观其变，不急着做决定",
		"effects": {"mood": 1},
		"tags": ["旁观"],
		"outcome": "你选择先看一看，让事情自己发展。"
	},
	{
		"id": "auto_fill",
		"text": "先把这件事放一放",
		"effects": {},
		"tags": ["观望"],
		"outcome": "你没有急着回应，日子照常继续。"
	},
	{
		"id": "auto_fill",
		"text": "转身离开，不去想它",
		"effects": {"mood": -1},
		"tags": ["回避"],
		"outcome": "你离开了那个场面，心里却记了一会儿。"
	},
	{
		"id": "auto_fill",
		"text": "照常过日子，什么也不做",
		"effects": {"mood": 1, "health": 1},
		"tags": ["日常"],
		"outcome": "你把注意力放回自己的日子上。"
	}
]

## 强制队列：{kind, npc_id, npc_name}
var _forced_queue: Array[Dictionary] = []
var _active_event: EventDefinition = null
## 距离上次事件的年数，用于保底节奏。
var _years_since_event: int = 0
## 上一次强制涟漪事件的年份，用于避免连续多年都是 NPC 事件。
var _last_forced_age: int = -99
var _rng: RandomNumberGenerator


func reset_run() -> void:
	_active_event = null
	_forced_queue.clear()
	_years_since_event = 0
	_last_forced_age = -99
	_rng = RNGService.stream("events")
	EventGenerator.reset_run()
	ConsequenceLedger.reset_run()
	HazardLedger.reset_run()


## 每年由 GameDirector 调用；决定是否弹出事件。
func advance_year() -> void:
	if GameState.is_dead or _active_event != null:
		return

	_years_since_event += 1

	var forced := _take_forced_event()
	if forced != null:
		_last_forced_age = GameState.age
		_present(forced)
		return

	var guarantee_gap := int(ConfigService.get_value("event_guarantee_gap", 2))
	var guaranteed := _years_since_event >= guarantee_gap
	if GameState.age <= 0 and bool(ConfigService.get_value("first_event_guaranteed", true)):
		guaranteed = true

	if not guaranteed:
		var chance := float(ConfigService.get_value("event_chance", 0.9))
		if _rng.randf() > chance:
			EventBus.world_log_added.emit("这一年风平浪静。")
			return

	var event := _pick_event()
	if event == null:
		EventBus.world_log_added.emit("这一年风平浪静。")
		return

	_present(event)


## 强制队列：由 NPC 命运推来的事件，优先于常规事件。
## 但至少间隔 3 年才会取一条，避免玩家的事件栏被 NPC 的命运占满。
func _take_forced_event() -> EventDefinition:
	if _forced_queue.is_empty():
		return null
	if GameState.age - _last_forced_age < 3:
		return null

	while not _forced_queue.is_empty():
		var item: Dictionary = _forced_queue.pop_front()
		var kind := str(item.get("kind", ""))
		var npc_id := str(item.get("npc_id", ""))
		var npc_name := str(item.get("npc_name", ""))
		var event := EventGenerator.generate_ripple(kind, npc_id, npc_name, GameState.age)
		if event == null:
			continue
		return event
	return null


## 优先取到期因果，其次生成常规事件。
func _pick_event() -> EventDefinition:
	if ConsequenceLedger.has_due(GameState.age):
		var chain_chance := float(ConfigService.get_value("consequence_event_chance", 0.75))
		if _rng.randf() <= chain_chance:
			var consequence := ConsequenceLedger.take_next_due(GameState.age)
			if not consequence.is_empty():
				var chain := EventGenerator.generate_followup(GameState.age, consequence)
				if chain != null:
					return chain

	return EventGenerator.generate(GameState.age)


func _present(event: EventDefinition) -> void:
	# 事件卡固定展示 4 个选项：不足补中性选项，超出则截断。
	_ensure_four_choices(event)
	_active_event = event
	_years_since_event = 0

	GameClock.pause_for_event()
	EventBus.world_log_added.emit("【事件】%s" % event.title)
	EventBus.event_presented.emit(event)


## 保证事件拥有 4 个可选项。
func _ensure_four_choices(event: EventDefinition) -> void:
	while event.choices.size() > 4:
		event.choices.pop_back()

	var fill_index := 0
	while event.choices.size() < 4:
		var variant_index := absi(int(hash(event.id)) + fill_index) % AUTO_FILL_CHOICES.size()
		var raw: Dictionary = AUTO_FILL_CHOICES[variant_index]
		var choice := EventChoiceDefinition.from_dict(raw)
		choice.id = "auto_fill_%d" % (fill_index + 1)
		event.choices.append(choice)
		fill_index += 1

	var default_exists := false
	for choice in event.choices:
		if choice.id == event.default_choice_id:
			default_exists = true
			break
	if not default_exists and not event.choices.is_empty():
		event.default_choice_id = event.choices[event.choices.size() - 1].id


## 玩家点击/按快捷键选择某个选项。
func resolve_choice(index: int) -> void:
	if _active_event == null:
		return

	var event := _active_event
	var choice := event.get_choice(index)
	if choice == null:
		choice = event.get_default_choice()
	if choice == null:
		_active_event = null
		GameClock.resume_event()
		return

	# 先清空活动事件，防止 UI 重复点击或超时导致二次结算。
	_active_event = null

	# PackedStringArray 不能直接用 Array() 构造，这里显式复制为普通数组，便于存档序列化。
	var choice_tags: Array = []
	for tag in choice.tags:
		choice_tags.append(str(tag))

	var entry := {
		"action_type": "event_choice",
		"year": GameState.age,
		"event_id": event.id,
		"event_title": event.title,
		"choice_id": choice.id,
		"choice_text": choice.text,
		"tags": choice_tags,
		"effects": choice.effects.duplicate(true)
	}

	# 致死判定先于收益结算：危险动作先掷生死，死亡则不享受选项收益，叙事更干净。
	# 死神来了式的核心——单个选项概率不高，但身上匹配的隐患越多，概率越被放大。
	var death_cause := _roll_lethal(event, choice)
	if not death_cause.is_empty():
		entry["died"] = true
		ActionLedger.record_entry(entry)
		EventBus.event_resolved.emit(entry)
		EventBus.world_log_added.emit(death_cause)
		GameState.die_by_event(death_cause)
		return

	GameState.apply_effects(choice.effects)
	ActionLedger.record_entry(entry)
	NpcWorld.apply_player_choice(choice, entry)
	# 把选项携带的后果种子交给未来。
	ConsequenceLedger.register_choice(choice, event, entry)
	# 活了下来，但可能留下了隐患（松动的房梁、结下的梁子、落下的病根……）。
	for hazard in choice.hazard_grants:
		HazardLedger.add_hazard(hazard, entry)

	EventBus.event_resolved.emit(entry)
	if not choice.outcome.is_empty():
		EventBus.world_log_added.emit(choice.outcome)

	# 若选择导致死亡，GameDirector 会停止时钟，这里不再恢复。
	if not GameState.is_dead:
		GameClock.resume_event()


## 死神来了式致死判定：返回空串表示存活，否则返回组合好的完整死因。
## 致死概率 = 选项基础风险 × 全局倍率 × (1 + 匹配隐患数 × 隐患加成)
##            × 低健康加成 × 幼年/老年脆弱加成，最后夹在风险上限内。
func _roll_lethal(event: EventDefinition, choice: EventChoiceDefinition) -> String:
	var base_risk := clampf(choice.death_risk, 0.0, 1.0)
	if base_risk <= 0.0:
		return ""

	var cfg: Dictionary = ConfigService.get_value("peril", {})

	# PackedStringArray 显式转普通数组，与 HazardLedger 的参数类型对齐。
	var event_tags: Array = []
	for tag in event.tags:
		event_tags.append(str(tag))
	var matched := HazardLedger.get_matching(event_tags)

	var risk := base_risk * float(cfg.get("risk_multiplier", 1.0))
	risk *= 1.0 + float(matched.size()) * float(cfg.get("hazard_bonus_per_match", 0.6))

	# 健康越低越脆弱：60 以下开始加成，健康 20 时约为 1.5 倍。
	var health := float(GameState.stats.get("health", 50.0))
	risk *= 1.0 + maxf(0.0, 60.0 - health) / 80.0

	# 幼年与老年是生命的脆弱期。
	var age := GameState.age
	if age <= int(cfg.get("fragile_age_young", 6)) or age >= int(cfg.get("fragile_age_old", 65)):
		risk *= float(cfg.get("fragile_age_factor", 1.25))

	risk = clampf(risk, 0.0, float(cfg.get("risk_cap", 0.85)))
	if _rng.randf() >= risk:
		return ""

	# 死因 = 致死结局文本 + 隐患回溯，拼成完整的因果链。
	var cause := choice.death_outcome
	if cause.is_empty():
		cause = "一场谁也没想到的意外"
	var recall := HazardLedger.pick_recall_line(matched)
	if not recall.is_empty():
		cause = "%s——%s" % [cause, recall]
	return cause


## 超时兜底：使用事件默认选项。
func resolve_default() -> void:
	if _active_event == null:
		return
	var choice := _active_event.get_default_choice()
	if choice == null:
		return
	var index := _active_event.choices.find(choice)
	resolve_choice(index)


## NPC 命运节点产生的涟漪事件排入下一年强制队列。
func queue_ripple(kind: String, npc_id: String, npc_name: String) -> void:
	if kind.is_empty():
		return
	for item in _forced_queue:
		if str(item.get("kind", "")) == kind and str(item.get("npc_id", "")) == npc_id:
			return
	if _forced_queue.size() >= 4:
		_forced_queue.pop_front()
	_forced_queue.append({
		"kind": kind,
		"npc_id": npc_id,
		"npc_name": npc_name
	})


func has_active_event() -> bool:
	return _active_event != null


func get_active_event() -> EventDefinition:
	return _active_event


func get_forced_count() -> int:
	return _forced_queue.size()
