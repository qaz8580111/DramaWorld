extends Node
## NPC 世界：生成与逐年模拟 NPC，并把玩家选择、NPC 之间的关系、世界标签串成命运网。
## 设计边界：
## - 这里不创建任何显示节点，只维护数据；显示层通过 EventBus 的 npc_spawned/npc_removed 同步。
## - NPC 的行为主线由 data/npcs/beats.json 驱动，可无限扩展。

const ARCHETYPES_PATH := "res://data/npcs/archetypes.json"
const BEATS_PATH := "res://data/npcs/beats.json"
const NAMES_PATH := "res://data/npcs/names.json"

## id -> 运行期 NPC 状态字典
var npcs: Dictionary = {}
## 世界标签热度：由 NPC 命运/玩家选择产生，会影响后续事件与命运条件
var world_tags: Dictionary = {}

var _archetypes: Array[NpcArchetype] = []
var _beats: Array[NpcBeat] = []
var _names: Dictionary = {}
var _used_names: Dictionary = {}
var _next_npc_id: int = 1
var _rng_life: RandomNumberGenerator
var _rng_social: RandomNumberGenerator


func _ready() -> void:
	_load_static_data()


## 一次性加载静态数据；JSON 解析失败时用最小兜底原型保证游戏仍可运行。
func _load_static_data() -> void:
	_archetypes.clear()
	var parsed: Variant = _parse_json_file(ARCHETYPES_PATH)
	if parsed is Dictionary:
		for raw in parsed.get("archetypes", []):
			if raw is Dictionary:
				_archetypes.append(NpcArchetype.from_dict(raw))

	if _archetypes.is_empty():
		var fallback := NpcArchetype.new()
		fallback.id = "fallback"
		fallback.role = "过客"
		fallback.traits = {"kindness": [40, 60], "ambition": [40, 60], "risk": [20, 50], "charm": [40, 60]}
		_archetypes.append(fallback)

	_beats.clear()
	parsed = _parse_json_file(BEATS_PATH)
	if parsed is Dictionary:
		for raw in parsed.get("beats", []):
			if raw is Dictionary:
				_beats.append(NpcBeat.from_dict(raw))

	_names = {}
	parsed = _parse_json_file(NAMES_PATH)
	if parsed is Dictionary:
		_names = parsed


func _parse_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_warning("NPC 数据文件不存在：%s" % path)
		return null
	var root: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if root == null:
		push_warning("NPC 数据文件解析失败：%s" % path)
	return root


## 新一局：清空旧世界并按配置生成 NPC。
func generate_world() -> void:
	clear_world()
	_rng_life = RNGService.stream("npc_life")
	_rng_social = RNGService.stream("npc_social")

	var target_count := int(ConfigService.get_value("npc_count", 50))
	for i in range(target_count):
		_spawn_npc(_rng_life.randi_range(0, 48))

	_build_relations()


func clear_world() -> void:
	for id in npcs.keys():
		EventBus.npc_removed.emit(str(id))
	npcs.clear()
	world_tags.clear()
	_used_names.clear()
	_next_npc_id = 1


## 每年推进：每个 NPC 老化、尝试命运节点，然后处理关系网与人口补充。
func advance_year() -> void:
	if GameState.is_dead:
		return

	for id in npcs.keys():
		var npc: Variant = npcs.get(id)
		if npc is Dictionary:
			_advance_npc(npc)

	_social_tick()
	_decay_world_tags()
	_replenish_population()


func _advance_npc(npc: Dictionary) -> void:
	npc.age = int(npc.age) + 1
	_apply_npc_drift(npc)

	if int(npc.age) >= int(npc.lifespan):
		_kill_npc(npc, "寿终")
		return
	if float(npc.health) <= 0.0:
		_kill_npc(npc, "病故")
		return

	_try_beat(npc)


func _apply_npc_drift(npc: Dictionary) -> void:
	var decline_start := int(ConfigService.get_value("npc_drift.health_decline_start_age", 50))
	if int(npc.age) >= decline_start:
		npc.health = float(npc.health) - float(ConfigService.get_value("npc_drift.health_decline_per_year", 0.6))
	npc.health = clampf(float(npc.health), 0.0, 100.0)
	npc.mood = clampf(float(npc.mood), 0.0, 100.0)
	npc.wealth = clampf(float(npc.wealth), -100.0, 300.0)


## 从命运节点池中按年龄/条件/权重挑选一个节点执行。
func _try_beat(npc: Dictionary) -> void:
	var chance := float(ConfigService.get_value("npc_beat_chance", 0.38))
	if _rng_life.randf() > chance:
		return

	var candidates: Array[NpcBeat] = []
	var scores: Array[float] = []
	for beat in _beats:
		if beat.weight <= 0.0:
			continue
		if int(npc.age) < beat.age_min or int(npc.age) > beat.age_max:
			continue
		if beat.once and npc.beat_history.has(beat.id):
			continue
		if beat.cooldown > 0 and npc.beat_last_year.has(beat.id):
			var last_year := int(npc.beat_last_year[beat.id])
			if GameState.age - last_year < beat.cooldown:
				continue
		if not _beat_conditions_pass(npc, beat.conditions):
			continue
		candidates.append(beat)
		scores.append(beat.weight)

	if candidates.is_empty():
		return

	var total := 0.0
	for score in scores:
		total += score
	var roll := _rng_life.randf_range(0.0, total)
	for i in range(candidates.size()):
		roll -= scores[i]
		if roll <= 0.0:
			_apply_beat(npc, candidates[i])
			return
	_apply_beat(npc, candidates[candidates.size() - 1])


## 命运节点条件：态度、性格、标签、世界风向、玩家年龄都可参与判断。
func _beat_conditions_pass(npc: Dictionary, conditions: Dictionary) -> bool:
	if conditions.is_empty():
		return true

	if conditions.has("opinion_to_player_min") and int(npc.opinion) < int(conditions["opinion_to_player_min"]):
		return false
	if conditions.has("opinion_to_player_max") and int(npc.opinion) > int(conditions["opinion_to_player_max"]):
		return false
	if conditions.has("player_age_min") and GameState.age < int(conditions["player_age_min"]):
		return false
	if conditions.has("player_age_max") and GameState.age > int(conditions["player_age_max"]):
		return false

	var traits_min: Variant = conditions.get("traits_min", {})
	if traits_min is Dictionary:
		for key in traits_min.keys():
			if int(npc.traits.get(str(key), 50)) < int(traits_min[key]):
				return false

	var flags_required: Variant = conditions.get("flags_required", [])
	if flags_required is Array:
		for flag in flags_required:
			if not npc.flags.has(str(flag)):
				return false

	var flags_forbidden: Variant = conditions.get("flags_forbidden", [])
	if flags_forbidden is Array:
		for flag in flags_forbidden:
			if npc.flags.has(str(flag)):
				return false

	var tags_any: Variant = conditions.get("world_tags_any", [])
	if tags_any is Array and not tags_any.is_empty():
		var found := false
		for tag in tags_any:
			if get_world_tag_heat(str(tag)) > 0.0:
				found = true
				break
		if not found:
			return false

	return true


func _apply_beat(npc: Dictionary, beat: NpcBeat) -> void:
	var text := beat.text.replace("{name}", str(npc.name))
	var effects := beat.effects

	if effects.has("health"):
		npc.health = float(npc.health) + float(effects["health"])
	if effects.has("mood"):
		npc.mood = float(npc.mood) + float(effects["mood"])
	if effects.has("wealth"):
		npc.wealth = float(npc.wealth) + float(effects["wealth"])
	if effects.has("opinion_to_player"):
		npc.opinion = int(npc.opinion) + int(effects["opinion_to_player"])
	if effects.has("lifespan_bonus"):
		npc.lifespan = int(npc.lifespan) + int(effects["lifespan_bonus"])

	npc.health = clampf(float(npc.health), 0.0, 100.0)
	npc.mood = clampf(float(npc.mood), 0.0, 100.0)
	npc.opinion = clampi(int(npc.opinion), -100, 100)

	var flags_add: Variant = effects.get("flags_add", [])
	if flags_add is Array:
		for flag in flags_add:
			if not npc.flags.has(str(flag)):
				npc.flags.append(str(flag))

	var world_tag := str(effects.get("world_tag", ""))
	if not world_tag.is_empty():
		add_world_tag(world_tag, float(effects.get("world_tag_heat", 2.0)))

	npc.beat_history[beat.id] = true
	npc.beat_last_year[beat.id] = GameState.age
	_append_fate(npc, beat.title, text)
	EventBus.npc_fate_changed.emit(str(npc.id), str(npc.name), beat.title)

	if _is_player_relevant(npc):
		EventBus.world_log_added.emit("%s：%s" % [str(npc.name), text])

	# 命运节点可以反向生成玩家事件（如婚礼、葬礼、背叛），进入事件导演的强制队列。
	# 只有与玩家真正相关的 NPC 才可能把事件推到玩家面前，避免刷屏。
	if not beat.player_event_kind.is_empty():
		_maybe_queue_ripple(npc, beat.player_event_kind)


## NPC 之间的关系每年会微妙变化，并影响彼此对玩家的态度。
func _social_tick() -> void:
	var ids: Array = npcs.keys()
	var chance := float(ConfigService.get_value("social_tick_chance", 0.28))

	for i in range(ids.size()):
		for j in range(i + 1, ids.size()):
			var a: Dictionary = npcs[ids[i]]
			var b: Dictionary = npcs[ids[j]]
			if not a.relations.has(b.id):
				continue
			if _rng_social.randf() > chance:
				continue

			var kindness := float(int(a.traits.get("kindness", 50)) + int(b.traits.get("kindness", 50))) / 2.0
			var risk := float(int(a.traits.get("risk", 30)) + int(b.traits.get("risk", 30))) / 2.0
			var delta := (kindness - risk) / 25.0 + _rng_social.randf_range(-5.0, 5.0)
			var new_relation := clampi(int(a.relations[b.id]) + int(round(delta)), -100, 100)
			a.relations[b.id] = new_relation
			b.relations[a.id] = new_relation

			# 态度传染：一个人讨厌玩家时，会逐渐影响身边亲近的人。
			if int(a.opinion) <= -30 and int(b.opinion) > 0:
				b.opinion = clampi(int(b.opinion) - 1, -100, 100)
			elif int(b.opinion) <= -30 and int(a.opinion) > 0:
				a.opinion = clampi(int(a.opinion) - 1, -100, 100)

			if new_relation <= -50:
				add_world_tag("纷争", 1.0)
				a.mood = clampf(float(a.mood) - 1.0, 0.0, 100.0)
				b.mood = clampf(float(b.mood) - 1.0, 0.0, 100.0)
			elif new_relation >= 70:
				add_world_tag("和睦", 1.0)
				a.mood = clampf(float(a.mood) + 1.0, 0.0, 100.0)
				b.mood = clampf(float(b.mood) + 1.0, 0.0, 100.0)


## 玩家事件选项对 NPC 的影响。scope 支持 all/家人/挚友/对手/具体 npc_id。
func apply_player_choice(choice: EventChoiceDefinition, entry: Dictionary) -> void:
	var cfg := choice.npc_effects
	if cfg.is_empty():
		return

	var scope := str(cfg.get("scope", "all"))
	var targets := _resolve_scope(scope)
	var opinion_delta := int(cfg.get("opinion_delta", 0))
	var flag := str(cfg.get("flag", ""))
	var world_tag := str(cfg.get("world_tag", ""))
	var tag_heat := float(cfg.get("world_tag_heat", 2.0))

	for npc in targets:
		if opinion_delta != 0:
			npc.opinion = clampi(int(npc.opinion) + opinion_delta, -100, 100)
			# 态度传导：大幅改变某个 NPC 对你的态度时，他的亲友/仇敌也会受波及。
			# 亲友跟着同方向变，仇敌跟着反方向变，形成"得罪一人，疏远一圈"。
			_spread_opinion_to_relations(npc, opinion_delta)
		if not flag.is_empty() and not npc.flags.has(flag):
			npc.flags.append(flag)

	if not world_tag.is_empty():
		add_world_tag(world_tag, tag_heat)

	if not targets.is_empty() and absi(opinion_delta) >= 8:
		var title := str(entry.get("event_title", "某件事"))
		EventBus.world_log_added.emit("因为「%s」，%s对你的看法改变了。" % [title, str(targets[0].name)])


## 把对单个 NPC 的态度变化按关系强度传导给他的亲友与仇敌。
## 传导系数固定在 0.3，且只对 |delta| >= 6 的显著变化生效，避免每个小动作都刷屏。
func _spread_opinion_to_relations(center: Dictionary, delta: int) -> void:
	if absi(delta) < 6:
		return
	var relations: Dictionary = center.get("relations", {})
	for other_id in relations.keys():
		var relation_value := int(relations[other_id])
		var other: Dictionary = npcs.get(str(other_id), {})
		if other.is_empty():
			continue
		var spread := 0
		if relation_value >= 40:
			# 亲友：同方向传导约 30%
			spread = int(round(float(delta) * 0.3))
		elif relation_value <= -40:
			# 仇敌：反方向微弱传导（敌人的敌人是朋友）
			spread = int(round(float(delta) * -0.15))
		if spread != 0:
			other.opinion = clampi(int(other.opinion) + spread, -100, 100)


func _resolve_scope(scope: String) -> Array:
	var result: Array = []
	if scope == "all":
		result = npcs.values()
	elif scope in ["家人", "挚友", "对手"]:
		for npc in npcs.values():
			if str(npc.role) == scope:
				result.append(npc)
	else:
		var specific: Variant = npcs.get(scope)
		if specific is Dictionary:
			result.append(specific)
	return result


## 玩家主动交谈：每年对同一个 NPC 只生效一次，并写入账本。
func player_interacted(npc_id: String) -> void:
	var npc: Variant = npcs.get(npc_id)
	if not (npc is Dictionary):
		return
	if int(npc.last_talk_year) == GameState.age:
		return

	npc.last_talk_year = GameState.age
	npc.opinion = clampi(int(npc.opinion) + int(ConfigService.get_value("talk_opinion_gain", 1)), -100, 100)
	ActionLedger.record_action("interact_npc", {
		"npc_id": npc_id,
		"npc_name": str(npc.name),
		"tags": ["交谈"]
	})
	EventBus.world_log_added.emit("你与%s交谈了片刻。" % str(npc.name))


func add_world_tag(tag: String, heat: float) -> void:
	if tag.is_empty():
		return
	var current := float(world_tags.get(tag, 0.0)) + heat
	world_tags[tag] = clampf(current, 0.0, 100.0)
	EventBus.world_tag_changed.emit(tag, float(world_tags[tag]))


func get_world_tag_heat(tag: String) -> float:
	return float(world_tags.get(tag, 0.0))


func _decay_world_tags() -> void:
	for tag in world_tags.keys():
		var decayed := float(world_tags[tag]) * 0.9
		if decayed < 0.5:
			world_tags.erase(tag)
		else:
			world_tags[tag] = decayed
			EventBus.world_tag_changed.emit(str(tag), decayed)


func _kill_npc(npc: Dictionary, cause: String) -> void:
	var npc_id := str(npc.id)
	_append_fate(npc, "离世", "%s因%s离开了这个世界。" % [str(npc.name), cause])
	EventBus.npc_fate_changed.emit(npc_id, str(npc.name), "离世")

	if _is_player_relevant(npc):
		EventBus.world_log_added.emit("%s离世了。你的人生里少了一个熟悉的人。" % str(npc.name))
		if int(npc.opinion) >= 20 or str(npc.role) in ["家人", "挚友"]:
			_maybe_queue_ripple(npc, "funeral")

	for other in npcs.values():
		other.relations.erase(npc_id)

	npcs.erase(npc_id)
	EventBus.npc_removed.emit(npc_id)


func _replenish_population() -> void:
	if not bool(ConfigService.get_value("npc_replenish", true)):
		return
	var target := int(ConfigService.get_value("npc_count", 50))
	var guard := 0
	while npcs.size() < target and guard < 20:
		guard += 1
		_spawn_npc(0)
		var new_ids: Array = npcs.keys()
		_link_relations(str(new_ids[new_ids.size() - 1]), new_ids)


func _spawn_npc(age_override: int = -1) -> void:
	var archetype := _pick_archetype()
	var npc_id := "npc_%03d" % _next_npc_id
	_next_npc_id += 1

	var npc_age := age_override
	if npc_age < 0:
		npc_age = _rng_life.randi_range(0, 48)

	var traits := {}
	for trait_key in archetype.traits.keys():
		var range_value: Variant = archetype.traits[trait_key]
		var low := 40
		var high := 60
		if range_value is Array and range_value.size() >= 2:
			low = int(range_value[0])
			high = int(range_value[1])
		elif range_value is int or range_value is float:
			low = int(range_value)
			high = int(range_value)
		traits[str(trait_key)] = _rng_life.randi_range(low, high)

	for required_trait in ["kindness", "ambition", "risk", "charm"]:
		if not traits.has(required_trait):
			traits[required_trait] = _rng_life.randi_range(40, 60)

	var npc := {
		"id": npc_id,
		"name": _generate_name(),
		"role": archetype.role,
		"color": archetype.color,
		"age": npc_age,
		"health": float(_rng_life.randi_range(archetype.health_min, archetype.health_max)),
		"mood": float(_rng_life.randi_range(archetype.mood_min, archetype.mood_max)),
		"wealth": float(_rng_life.randi_range(archetype.wealth_min, archetype.wealth_max)),
		"traits": traits,
		"lifespan": _rng_life.randi_range(archetype.lifespan_min, archetype.lifespan_max),
		"opinion": clampi(archetype.initial_opinion + _rng_life.randi_range(-5, 5), -100, 100),
		"flags": [],
		"fate_log": [],
		"beat_history": {},
		"beat_last_year": {},
		"relations": {},
		"last_talk_year": -1
	}
	npcs[npc_id] = npc
	EventBus.npc_spawned.emit(npc_id)


func _pick_archetype() -> NpcArchetype:
	var total := 0.0
	for archetype in _archetypes:
		total += maxf(0.0, archetype.weight)
	if total <= 0.0:
		return _archetypes[0]

	var roll := _rng_life.randf_range(0.0, total)
	for archetype in _archetypes:
		roll -= maxf(0.0, archetype.weight)
		if roll <= 0.0:
			return archetype
	return _archetypes[_archetypes.size() - 1]


func _generate_name() -> String:
	var surnames: Array = _names.get("surnames", ["无"])
	var given_names: Array = _names.get("given", ["名"])
	for attempt in range(40):
		var surname := str(surnames[_rng_life.randi_range(0, surnames.size() - 1)])
		var given := str(given_names[_rng_life.randi_range(0, given_names.size() - 1)])
		if _rng_life.randf() < 0.4 and given.length() < 2:
			given += str(given_names[_rng_life.randi_range(0, given_names.size() - 1)])
		var full_name := surname + given
		if not _used_names.has(full_name):
			_used_names[full_name] = true
			return full_name
	# 极端重名时退化为带编号的名字，保证唯一。
	var fallback := "%s%s%d" % [
		str(surnames[_rng_life.randi_range(0, surnames.size() - 1)]),
		str(given_names[_rng_life.randi_range(0, given_names.size() - 1)]),
		_next_npc_id
	]
	_used_names[fallback] = true
	return fallback


func _build_relations() -> void:
	var ids: Array = npcs.keys()
	for id in ids:
		_link_relations(str(id), ids)


func _link_relations(npc_id: String, ids: Array) -> void:
	var npc: Variant = npcs.get(npc_id)
	if not (npc is Dictionary):
		return

	var wanted := _rng_life.randi_range(2, 4)
	var attempts := 0
	while int(npc.relations.size()) < wanted and attempts < 40:
		attempts += 1
		var other_id := str(ids[_rng_life.randi_range(0, ids.size() - 1)])
		if other_id == npc_id or npc.relations.has(other_id):
			continue
		var other: Variant = npcs.get(other_id)
		if not (other is Dictionary):
			continue

		var relation := _rng_life.randi_range(-30, 60)
		if str(npc.role) == str(other.role):
			relation += 15
		relation = clampi(relation, -100, 100)
		npc.relations[other_id] = relation
		other.relations[npc_id] = relation


func _append_fate(npc: Dictionary, title: String, text: String) -> void:
	npc.fate_log.append({
		"year": GameState.age,
		"title": title,
		"text": text
	})
	if npc.fate_log.size() > 8:
		npc.fate_log.pop_front()


func _is_player_relevant(npc: Dictionary) -> bool:
	return str(npc.role) in ["家人", "挚友", "对手"] \
		or int(npc.opinion) >= 30 \
		or npc.flags.has("恩人") \
		or npc.flags.has("仇人")


## 相关 NPC 的命运事件只有一定概率反馈给玩家，避免强制事件挤占普通事件。
## kind 只描述事件类型（wedding/visit/betrayal/funeral），具体内容由生成器组合。
func _maybe_queue_ripple(npc: Dictionary, kind: String) -> void:
	if kind.is_empty():
		return
	if not _is_player_relevant(npc):
		return
	var chance := float(ConfigService.get_value("npc_ripple_chance", 0.15))
	if _rng_life.randf() > chance:
		return
	EventDirector.queue_ripple(kind, str(npc.id), str(npc.name))


## UI 读取用：返回副本，避免外部意外修改世界状态。
func get_npc(npc_id: String) -> Dictionary:
	var npc: Variant = npcs.get(npc_id)
	if not (npc is Dictionary):
		return {}
	return npc.duplicate(true)


func get_population() -> int:
	return npcs.size()
